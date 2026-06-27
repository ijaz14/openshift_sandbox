#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh — One-time setup for OCP on Azure (apigwnp-sandbox)
#
# Run this ONCE before the first pipeline execution.
# Prerequisites: Azure CLI installed, logged in as Owner on apigwnp-sandbox
# =============================================================================
set -euo pipefail

# ── CONFIG — edit these ───────────────────────────────────────────────────────
SUBSCRIPTION_ID="<YOUR-APIGWNP-SANDBOX-SUBSCRIPTION-ID>"
LOCATION="eastus"
CLUSTER_NAME="ocp-sandbox"
BASE_DOMAIN="<YOUR-BASE-DOMAIN>"               # e.g. sandbox.example.com
BASE_DOMAIN_RG="<DNS-ZONE-RESOURCE-GROUP>"     # RG containing the Azure DNS zone
SUPPORTING_RG="${CLUSTER_NAME}-mgmt-rg"

# Existing network details
VNET_RG="<EXISTING-VNET-RESOURCE-GROUP>"
VNET_NAME="<EXISTING-VNET-NAME>"
MASTER_SUBNET="<EXISTING-MASTER-SUBNET-NAME>"
WORKER_SUBNET="<EXISTING-WORKER-SUBNET-NAME>"
MACHINE_NETWORK_CIDR="<VNET-OR-SUBNET-CIDR>"  # e.g. 10.0.0.0/16

# OCP pull secret (from cloud.redhat.com)
OCP_PULL_SECRET_FILE="$HOME/.openshift/pull-secret.json"
# ─────────────────────────────────────────────────────────────────────────────

echo "================================================================="
echo "  OCP Bootstrap — apigwnp-sandbox"
echo "================================================================="

az account set --subscription "$SUBSCRIPTION_ID"
echo "✓ Subscription set: $SUBSCRIPTION_ID"

# ── 1. Create management resource group ──────────────────────────────────────
echo ""
echo "── Step 1: Create management resource group ──"
az group create \
  --name "$SUPPORTING_RG" \
  --location "$LOCATION" \
  --tags "purpose=ocp-mgmt" "cluster=$CLUSTER_NAME"
echo "✓ Resource group: $SUPPORTING_RG"

# ── 2. Create Service Principal for OCP installer ────────────────────────────
echo ""
echo "── Step 2: Create Service Principal for OCP installer ──"
SP_JSON=$(az ad sp create-for-rbac \
  --name "sp-ocp-${CLUSTER_NAME}-installer" \
  --role Contributor \
  --scopes "/subscriptions/${SUBSCRIPTION_ID}" \
  --output json)

SP_APP_ID=$(echo "$SP_JSON" | python3 -c "import sys,json; print(json.load(sys.stdin)['appId'])")
SP_SECRET=$(echo "$SP_JSON"  | python3 -c "import sys,json; print(json.load(sys.stdin)['password'])")
SP_TENANT=$(echo "$SP_JSON"  | python3 -c "import sys,json; print(json.load(sys.stdin)['tenant'])")
SP_OBJ_ID=$(az ad sp show --id "$SP_APP_ID" --query id -o tsv)

echo "✓ Service Principal created: $SP_APP_ID"

# Additional required roles for IPI
for ROLE in "User Access Administrator" "Network Contributor"; do
  az role assignment create \
    --assignee "$SP_APP_ID" \
    --role "$ROLE" \
    --scope "/subscriptions/${SUBSCRIPTION_ID}" \
    --only-show-errors || echo "  Role '$ROLE' may already exist"
done
echo "✓ RBAC roles assigned"

# ── 3. Deploy supporting ARM infra (Key Vault + Storage) ─────────────────────
echo ""
echo "── Step 3: Deploy Key Vault and Storage Account ──"
PIPELINE_SP_OBJ_ID=$(az ad signed-in-user show --query id -o tsv 2>/dev/null || \
  az ad sp show --id "$(az account show --query user.name -o tsv)" --query id -o tsv)

DEPLOY_OUTPUT=$(az deployment group create \
  --resource-group "$SUPPORTING_RG" \
  --template-file "$(dirname "$0")/../arm-templates/supporting-infra.json" \
  --parameters \
      clusterName="$CLUSTER_NAME" \
      installerSpObjectId="$SP_OBJ_ID" \
      devOpsPipelineSpObjectId="$PIPELINE_SP_OBJ_ID" \
  --output json)

KEY_VAULT_NAME=$(echo "$DEPLOY_OUTPUT" | \
  python3 -c "import sys,json; print(json.load(sys.stdin)['properties']['outputs']['keyVaultName']['value'])")
echo "✓ Key Vault deployed: $KEY_VAULT_NAME"

# ── 4. Store pull secret in Key Vault ────────────────────────────────────────
echo ""
echo "── Step 4: Store pull secret in Key Vault ──"
if [ -f "$OCP_PULL_SECRET_FILE" ]; then
  az keyvault secret set \
    --vault-name "$KEY_VAULT_NAME" \
    --name "ocp-pull-secret" \
    --file "$OCP_PULL_SECRET_FILE" \
    --only-show-errors
  echo "✓ Pull secret stored in Key Vault"
else
  echo "⚠  Pull secret file not found at $OCP_PULL_SECRET_FILE"
  echo "   Store it manually: az keyvault secret set --vault-name $KEY_VAULT_NAME --name ocp-pull-secret --value '<paste-pull-secret>'"
fi

# ── 5. Generate SSH keypair ───────────────────────────────────────────────────
echo ""
echo "── Step 5: Generate SSH keypair ──"
SSH_KEY_PATH="$HOME/.ssh/ocp-${CLUSTER_NAME}"
if [ ! -f "$SSH_KEY_PATH" ]; then
  ssh-keygen -t rsa -b 4096 -f "$SSH_KEY_PATH" -N "" -C "ocp-${CLUSTER_NAME}"
fi
SSH_PUBLIC_KEY=$(cat "${SSH_KEY_PATH}.pub")

az keyvault secret set \
  --vault-name "$KEY_VAULT_NAME" \
  --name "ocp-ssh-private-key" \
  --file "${SSH_KEY_PATH}" \
  --only-show-errors
echo "✓ SSH key stored in Key Vault"

# ── 6. Print Azure DevOps Library Group variables ────────────────────────────
echo ""
echo "================================================================="
echo "  AZURE DEVOPS LIBRARY GROUP: 'ocp-sandbox-secrets'"
echo "  Create this group and add the following variables:"
echo "================================================================="
echo ""
echo "  AZURE_SERVICE_CONNECTION  = <your-ado-service-connection-name>"
echo "  SUBSCRIPTION_ID           = $SUBSCRIPTION_ID"
echo "  AZURE_TENANT_ID           = $SP_TENANT"
echo "  OCP_SP_APP_ID             = $SP_APP_ID"
echo "  OCP_SP_SECRET             = $SP_SECRET         [mark SECRET]"
echo "  KEY_VAULT_NAME            = $KEY_VAULT_NAME"
echo "  NETWORK_RG                = $VNET_RG"
echo "  EXISTING_VNET_NAME        = $VNET_NAME"
echo "  EXISTING_MASTER_SUBNET    = $MASTER_SUBNET"
echo "  EXISTING_WORKER_SUBNET    = $WORKER_SUBNET"
echo "  MACHINE_NETWORK_CIDR      = $MACHINE_NETWORK_CIDR"
echo "  BASE_DOMAIN               = $BASE_DOMAIN"
echo "  BASE_DOMAIN_RG            = $BASE_DOMAIN_RG"
echo "  OCP_PULL_SECRET           = <retrieve from KV>  [mark SECRET]"
echo "  OCP_SSH_PUBLIC_KEY        = $SSH_PUBLIC_KEY"
echo ""
echo "================================================================="
echo "  Bootstrap complete ✓"
echo "  You can now run the Deploy pipeline in Azure DevOps."
echo "================================================================="
