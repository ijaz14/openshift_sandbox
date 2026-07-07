#!/usr/bin/env bash
set -euo pipefail

subscription_id="${AZURE_SUBSCRIPTION_ID:-}"
tenant_id="${AZURE_TENANT_ID:-${tenantId:-}}"
service_principal_id="${servicePrincipalId:-${AZURE_CLIENT_ID:-}}"
service_principal_key="${servicePrincipalKey:-${AZURE_CLIENT_SECRET:-}}"
resource_group="${OCP_RESOURCE_GROUP:-openshift-cluster-lab-54mld-rg}"
keyvault_name="${KEYVAULT_NAME:-kvadhahgwlabdc101cmk}"
vnet_rg="${VNET_RG:-ocplab-network-rg}"
vnet_name="${VNET_NAME:-ocplab-network-vnet}"
master_subnet="${MASTER_SUBNET:-ocplab-network-master-subnet}"
worker_subnet="${WORKER_SUBNET:-ocplab-network-worker-subnet}"
network_cidr="${NETWORK_CIDR:-10.16.0.0/16}"
master_subnet_cidr="${MASTER_SUBNET_CIDR:-10.16.0.0/24}"
worker_subnet_cidr="${WORKER_SUBNET_CIDR:-10.16.1.0/24}"
service_network="${SERVICE_NETWORK:-172.60.0.0/16}"

if [[ -z "$subscription_id" || -z "$tenant_id" || -z "$service_principal_id" || -z "$service_principal_key" ]]; then
  echo "Missing required Azure environment variables" >&2
  exit 1
fi

az login --service-principal --username "$service_principal_id" --password "$service_principal_key" --tenant "$tenant_id" >/dev/null
az account set --subscription "$subscription_id"

az group create --name "$resource_group" --location australiaeast >/dev/null
az keyvault create --name "$keyvault_name" --resource-group "$resource_group" --location australiaeast --enable-rbac-authorization false >/dev/null
az group create --name "$vnet_rg" --location australiaeast >/dev/null
az network vnet create --resource-group "$vnet_rg" --name "$vnet_name" --address-prefixes "$network_cidr" >/dev/null
az network vnet subnet create --resource-group "$vnet_rg" --vnet-name "$vnet_name" --name "$master_subnet" --address-prefixes "$master_subnet_cidr" >/dev/null
az network vnet subnet create --resource-group "$vnet_rg" --vnet-name "$vnet_name" --name "$worker_subnet" --address-prefixes "$worker_subnet_cidr" >/dev/null

echo "Azure infrastructure bootstrap complete"
