# OpenShift 4 on Azure — apigwnp-sandbox
## Azure DevOps CI/CD (No Terraform | No Ansible)

This repository contains everything needed to **deploy**, **destroy**, and **scale** an OpenShift 4 cluster on Azure using the native IPI (Installer-Provisioned Infrastructure) installer, driven entirely by Azure DevOps pipelines and Azure CLI.

---

## Architecture Overview

```
apigwnp-sandbox subscription
│
├── [Pre-existing] Network Resource Group
│   └── VNet + Master Subnet + Worker Subnet
│
├── ocp-sandbox-mgmt-rg  (management — permanent)
│   ├── Key Vault         ← kubeconfig, metadata, secrets
│   └── Storage Account   ← installer state backup
│
└── ocp-sandbox-rg  (cluster — ephemeral, created/destroyed by pipeline)
    ├── 3× Master VMs     (Standard_D8s_v3, Premium SSD)
    ├── 1× Worker VM      (Standard_D4s_v3, scalable)
    ├── Internal Load Balancer
    ├── Public Load Balancer
    ├── API/Ingress IPs
    └── Managed Disks
```

### Node Sizing

| Role    | VM SKU           | OS Disk  | Count     |
|---------|------------------|----------|-----------|
| Master  | Standard_D8s_v3  | 1 TiB Premium SSD | 3 (fixed) |
| Worker  | Standard_D4s_v3  | 512 GiB Premium SSD | 1–N (scalable) |

---

## Repository Structure

```
openshift-azure/
├── pipelines/
│   ├── deploy-cluster.yml    ← Deploy pipeline
│   ├── destroy-cluster.yml   ← Destroy pipeline
│   └── scale-workers.yml     ← Scale workers up/down
├── arm-templates/
│   └── supporting-infra.json ← Key Vault + Storage (one-time)
├── scripts/
│   ├── bootstrap.sh          ← One-time setup script
│   └── save-cluster-metadata.sh
└── README.md
```

---

## Prerequisites

### 1. Azure Requirements
- **Subscription**: `apigwnp-sandbox`
- **Role**: `Owner` on the subscription (for SP creation + role assignments)
- **Azure DNS Zone** for your base domain (e.g. `sandbox.example.com`)
- Pre-existing VNet with:
  - Master subnet (≥ /27, no existing NSG blocking OCP ports)
  - Worker subnet (≥ /27)

### 2. Red Hat Requirements
- **Pull Secret** from [cloud.redhat.com](https://cloud.redhat.com/openshift/install/azure/installer-provisioned)
- OpenShift subscription (can be trial/ROSA/eval)

### 3. Azure DevOps Requirements
- Azure DevOps organization and project
- **Service Connection** (type: Azure Resource Manager, Subscription scope) to `apigwnp-sandbox`
- Agent pool with internet access (Microsoft-hosted `ubuntu-22.04` works)

---

## Step-by-Step Setup

### Step 1 — Run Bootstrap (once)

```bash
# Clone this repo, then:
cd openshift-azure/scripts
chmod +x bootstrap.sh
./bootstrap.sh
```

This script:
- Creates the `ocp-sandbox-mgmt-rg` management resource group
- Creates the OCP installer Service Principal with required roles
- Deploys the Key Vault and Storage Account (via ARM template)
- Stores the SSH key in Key Vault
- Prints all variables needed for the ADO Library Group

### Step 2 — Create Azure DevOps Library Group

In Azure DevOps → **Pipelines → Library → + Variable Group**

Name: `ocp-sandbox-secrets`

Add these variables (mark secrets as secret 🔒):

| Variable | Value | Secret? |
|---|---|---|
| `AZURE_SERVICE_CONNECTION` | Name of your ADO service connection | No |
| `SUBSCRIPTION_ID` | apigwnp-sandbox subscription ID | No |
| `AZURE_TENANT_ID` | Azure tenant ID | No |
| `OCP_SP_APP_ID` | Installer SP App ID (from bootstrap output) | No |
| `OCP_SP_SECRET` | Installer SP secret | 🔒 Yes |
| `KEY_VAULT_NAME` | Key Vault name (from bootstrap output) | No |
| `NETWORK_RG` | Existing VNet resource group name | No |
| `EXISTING_VNET_NAME` | Existing VNet name | No |
| `EXISTING_MASTER_SUBNET` | Master subnet name | No |
| `EXISTING_WORKER_SUBNET` | Worker subnet name | No |
| `MACHINE_NETWORK_CIDR` | VNet/subnet CIDR e.g. `10.0.0.0/16` | No |
| `BASE_DOMAIN` | DNS base domain e.g. `sandbox.example.com` | No |
| `BASE_DOMAIN_RG` | RG containing the Azure DNS zone | No |
| `OCP_PULL_SECRET` | Red Hat pull secret JSON | 🔒 Yes |
| `OCP_SSH_PUBLIC_KEY` | SSH public key content | No |

### Step 3 — Import Pipelines into Azure DevOps

For each YAML file in `pipelines/`:

1. Azure DevOps → **Pipelines → New Pipeline**
2. Select **Azure Repos Git** (or your source)
3. Select **Existing Azure Pipelines YAML file**
4. Choose the path to the `.yml` file

---

## Usage

### Deploy Cluster

Run **`deploy-cluster.yml`** pipeline manually.

Parameters:
- `clusterName` — Name for the cluster (default: `ocp-sandbox`)
- `workerReplicas` — Initial worker count (default: `1`)
- `workerVmSize` — Worker VM SKU
- `masterVmSize` — Master VM SKU

**Duration**: ~45–60 minutes

**Stages**:
1. Validate — checks subscription access and existing network
2. PrepareNetwork — configures subnets for OCP, assigns RBAC
3. DeployCluster — runs `openshift-install create cluster`
4. ValidateCluster — checks node/operator status

### Destroy Cluster

Run **`destroy-cluster.yml`** pipeline manually.

⚠️ **Safety gate**: You must type `DESTROY` in the confirmation parameter.

**Duration**: ~20–30 minutes

**Stages**:
1. SafetyGate — validates confirmation
2. DestroyCluster — runs `openshift-install destroy cluster`
3. Cleanup — removes residual RGs, Key Vault secrets, reverts subnets

### Scale Workers

Run **`scale-workers.yml`** pipeline manually.

Parameters:
- `clusterName` — Cluster to scale
- `workerReplicas` — Target worker count

This patches OpenShift `MachineSet` objects; Azure VMs are provisioned/terminated automatically by the Machine API. **No cluster restart needed.**

---

## Destroy → Redeploy Cycle

```
Run destroy-cluster  →  Wait ~25 min  →  Run deploy-cluster
```

The management resource group (`ocp-sandbox-mgmt-rg`) and all its contents (Key Vault, Storage) persist across cycles. Only the ephemeral cluster resource group (`ocp-sandbox-rg`) is created and destroyed.

---

## Network Requirements

The pre-existing subnets must meet these requirements:

| Requirement | Detail |
|---|---|
| Master subnet size | Minimum `/27` (3 masters × 1 NIC + LB) |
| Worker subnet size | Minimum `/27`, size for expected scale |
| NSG rules | Allow 6443 (API), 22623 (MCS), 443, 80 from load balancer |
| No subnet delegation | IPI manages its own subnet bindings |
| Private endpoint policy | Will be disabled by pipeline (re-enabled on destroy) |

---

## Security Notes

- The OCP installer SP secret is stored only in the ADO Library Group (marked secret) and never logged
- kubeconfig is stored in Azure Key Vault and downloaded per pipeline run; never committed to git
- `metadata.json` is persisted to Key Vault after install — required for clean destroy
- SSH private key is in Key Vault; public key is embedded in VM image at install time
- Pull secret is in ADO Library as a secret variable — never appears in logs

---

## Troubleshooting

| Issue | Resolution |
|---|---|
| Install fails at bootstrap | Check SP has `Contributor` + `User Access Administrator` on subscription |
| Install fails with network error | Verify subnets exist and CIDRs match `MACHINE_NETWORK_CIDR` |
| Destroy fails — metadata not found | Manually delete `ocp-sandbox-rg` via Azure Portal |
| DNS not resolving | Ensure Azure DNS zone for `BASE_DOMAIN` exists in `BASE_DOMAIN_RG` |
| Operator degraded post-install | Wait 15 min; run `oc get co` and check individual operator logs |

---

## OCP Version Upgrades

To upgrade the cluster version, change `OCP_VERSION` in each pipeline and run the **destroy → redeploy** cycle. For in-place upgrades of a running cluster, use:

```bash
oc adm upgrade --to-latest=true
```
