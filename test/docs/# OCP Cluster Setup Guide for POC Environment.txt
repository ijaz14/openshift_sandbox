# OCP Cluster Setup Guide for POC Environment
## Creating a 3 Master + 1 Worker Node Cluster

This guide explains how to use the provided pipelines and playbooks to create an OpenShift Container Platform (OCP) cluster with 3 master nodes and 1 worker node in the POC environment.

---

## Prerequisites

1. **Azure Subscription**: Access to Azure subscription with appropriate permissions
2. **Service Principal**: Service principal credentials for Azure authentication
3. **Azure DevOps Agent**: Access to a DevOps agent pool for POC environment
4. **Key Vault Secrets**:
   - `pipeline-openshift-pullsecret`: OCP pull secret from Red Hat
   - `pipeline-openshift-kubeconfig`: Kubeconfig for post-installation configuration
5. **Network Infrastructure**: Pre-provisioned VNets, subnets, and DNS zones
6. **Storage**: Storage accounts for bootstrapping and image registry

---

## Architecture Overview

The deployment is orchestrated through:
- **Main Playbook**: `install-openshift-cluster.yml` - Runs 5 sequential roles
- **Installation Roles**:
  1. `initialise` - Downloads OCP installer, creates configs and manifests
  2. `storage-account-v2` - Sets up storage accounts
  3. `managed-identity` - Creates Azure managed identities
  4. `control-plane` - Deploys bootstrap node and master nodes
  5. `workers` - Deploys worker nodes and scales the cluster

---

## Configuration Requirements for POC

### 1. Create POC Environment Variables File

Create or update: `environments/poc/group_vars/all/all.yaml`

```yaml
---
# Azure Account configurations
tenant_id: <your-tenant-id>
azure_region: australiaeast
subscription_id: <your-subscription-id>

# General configurations
cluster_name: adha-hgw-lab-poc
cluster_version_pin: 4.18.26  # Or desired OCP version
base_resource_name: adha-hgw-lab-poc
install_path: ./config/install
kubeconfig_path: ./config/install/auth/kubeconfig

# DNS specific configurations
base_domain: <your-base-domain>  # e.g., delhealthlab.com
base_domain_rg: <resource-group-for-dns>
private_dns: adha-hgw-lab-poc.<your-base-domain>
private_dns_resourceid: /subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.Network/privateDnsZones/adha-hgw-lab-poc.<your-base-domain>

# Subnet IDs (Pre-existing infrastructure)
devopssubnet_id: "/subscriptions/.../DevOpsAgentSubnet"
mastersubnet_id: "/subscriptions/.../OcpMaster01Subnet"
workersubnet_id: "/subscriptions/.../OcpWorker01Subnet"

# Network configurations
vnet_rg: <your-vnet-resource-group>
vnet_name: <your-vnet-name>
cluster_network_cidr: 12.126.0.0/14      # Pod network CIDR
machine_network_cidr: 10.16.0.0/16        # Machine network CIDR
service_network: 172.60.0.0/16            # Service network CIDR

# Storage configuration
storage_sa: adhahgwlabpocstraccnt         # Storage account name (must be unique globally)
storage_sa_v2: adhahgwlabpocstracnt2      # Additional storage account for images

# Master VM configurations - 3 Masters
master_subnet: ocplab-network-master-subnet
master_compute_type: Standard_D8s_v3      # VM SKU for masters
master_hyperthreading: Enabled
master_replicas: 3                         # 3 master nodes

# Worker VM configurations - 1 Worker
worker_subnet: ocplab-network-worker-subnet
worker_compute_type: Standard_D8s_v3      # VM SKU for workers
worker_hyperthreading: Enabled
worker_replicas: 1                         # 1 worker node

# Managed Identity and Resource Group
managedidentity_name: uai-adha-hgw-poc-ocp-infra
ocp_resource_group: openshift-cluster-lab-poc-rg  # Resource group for OCP resources
credentials_mode: Passthrough              # Authentication mode

# Encryption (Optional)
disk_encryption_resourceid: /subscriptions/.../providers/Microsoft.Compute/diskEncryptionSets/des-adha-hgw-lab-poc-01
kv_rg: <keyvault-resource-group>
keyvault_name: kvadhahgwlabpoc01
keyvault_name_secrets: kvadhahgwlabpoc01

# SSH Key (Public key for node access)
ssh_key: "ssh-rsa AAAA... <your-public-key>"

# Load Balancer IPs (Must be available in the machine network CIDR)
internal_lb_ip: 10.16.0.5
internal_lb_apps_id: 10.16.0.6

# Workers machine pattern (for policy management)
workers_machine_pattern: "vm-adha-hgw-lab-poc-*-ocp-worker*"
infra_machine_pattern: "vm-adha-hgw-lab-poc-*-ocp-infra*"
policydefname: policy-definition
policyassignment: policy-assignment
policyparams: policy-parameters

# Additional configurations for storage and encryption
sa_encryption_kv_uri: https://<keyvault-name>.vault.azure.net/
sa_encryption_key_name: <key-name>
sa_pv_name: adhapocpvstraccnt
sa_pv_kv_rg: <keyvault-resource-group>
```

### 2. Important Node Count Configuration

The key parameters for your 3 master + 1 worker setup:
```yaml
master_replicas: 3    # Creates 3 master nodes
worker_replicas: 1    # Creates 1 worker node initially
```

---

## Deployment Steps

### Step 1: Prepare the Infrastructure

Ensure these Azure resources exist in the POC subscription:
- Resource Group: `openshift-cluster-lab-poc-rg`
- Virtual Network with subnets:
  - Master subnet (e.g., `ocplab-network-master-subnet`)
  - Worker subnet (e.g., `ocplab-network-worker-subnet`)
  - DevOps Agent subnet
- Private DNS Zone: `adha-hgw-lab-poc.<your-base-domain>`
- Storage Accounts (will be created by playbook if not existing)
- Managed Identity (will be created)
- Key Vault with secrets:
  - `pipeline-openshift-pullsecret`
  - `pipeline-openshift-kubeconfig`

### Step 2: Create Azure DevOps Pipeline for POC

Create a new pipeline file: `azure-pipelines-poc-cluster-setup.yml`

```yaml
name: poc-cluster-deployment

parameters:
- name: deploymentStage
  displayName: Deployment Stage
  type: string
  default: poc-cluster
  values:
  - poc-cluster

trigger: none

stages:
  - stage: PocOpenshiftClusterSetup
    displayName: POC OpenShift Cluster Setup (3 Masters + 1 Worker)
    pool: pool-adha-hgw-poc-01-devops-agents  # POC agent pool
    jobs:
    - job: RunCLICommands
      timeoutInMinutes: 180
      steps:
      - task: AzureCLI@2
        displayName: Setup OpenShift cluster for POC
        name: setup_poc_openshift_cluster
        inputs:
          azureSubscription: 'sc-poc-devops-azure-hgw-infra'  # POC service connection
          addSpnToEnvironment: true
          scriptType: 'bash'
          scriptLocation: 'inlineScript'
          inlineScript: |
            echo "Starting OCP Cluster deployment for POC environment"
            ansible-playbook -i ./environments/poc \
              install-openshift-cluster.yml \
              -e "servicePrincipalId=$servicePrincipalId" \
              -e "servicePrincipalKey=$servicePrincipalKey" \
              -v

  - stage: PocOpenshiftPostConfig
    displayName: POC OpenShift Post-Deployment Configuration
    dependsOn: PocOpenshiftClusterSetup
    condition: succeeded()
    pool: pool-adha-hgw-poc-01-devops-agents
    jobs:
    - job: RunPostConfigSteps
      timeoutInMinutes: 120
      steps:
      - task: AzureCLI@2
        displayName: Run post-deployment configurations
        name: setup_argocd_auth_dns
        inputs:
          azureSubscription: 'sc-poc-devops-azure-hgw-infra'
          addSpnToEnvironment: true
          scriptType: 'bash'
          scriptLocation: 'inlineScript'
          inlineScript: |
            # Run additional setup playbooks as needed
            ansible-playbook -i ./environments/poc setup-ingress-cert.yml \
              -e "servicePrincipalId=$servicePrincipalId" \
              -e "servicePrincipalKey=$servicePrincipalKey"
```

### Step 3: Execute the Pipeline

**Option A: Using Azure DevOps Pipeline UI**
1. Navigate to Azure DevOps project
2. Create or select the pipeline: `azure-pipelines-poc-cluster-setup.yml`
3. Click "Run Pipeline"
4. Ensure the correct service connection is selected: `sc-poc-devops-azure-hgw-infra`
5. Monitor the job execution (typically takes 180-200 minutes)

**Option B: Running Locally from DevOps Agent**
```bash
cd /path/to/repository
ansible-playbook -i ./environments/poc install-openshift-cluster.yml \
  -e "servicePrincipalId=<SP-CLIENT-ID>" \
  -e "servicePrincipalKey=<SP-CLIENT-SECRET>" \
  -v
```

---

## Deployment Process Details

### Phase 1: Initialization (Role: `initialise`)
- Downloads OCP installer (v4.18.26 or specified version)
- Retrieves pull secret from Key Vault
- Generates install-config.yaml with 3 master and 1 worker configuration
- Creates manifests (DNS, ingress, network configs)
- Generates ignition configurations for all nodes

### Phase 2: Storage & Identity (Roles: `storage-account-v2`, `managed-identity`)
- Creates storage accounts for bootstrap and image registry
- Sets up managed identities for Azure integration
- Configures disk encryption if specified

### Phase 3: Control Plane Deployment (Role: `control-plane`)
- Creates Azure Load Balancers (API and Apps LB)
- Creates DNS Record Sets
- Creates RHCOS image in Azure
- Deploys Bootstrap node (temporary, used for cluster bootstrap)
- Deploys 3 Master nodes with persistence
- Masters have all required OCP components (etcd, API server, controller manager, scheduler)

### Phase 4: Worker Deployment (Role: `workers`)
- Deploys 1 Worker node
- Applies machine-sets for infrastructure and worker scaling
- Waits for cluster to become fully operational
- Configures image registry storage

---

## Monitoring Deployment

### Check Cluster Installation Progress

```bash
# SSH into the DevOps agent or a machine with kubeconfig access
export KUBECONFIG=./config/install/auth/kubeconfig

# Check master nodes
oc get nodes -l node-role.kubernetes.io/master

# Check worker nodes
oc get nodes -l node-role.kubernetes.io/worker

# Check cluster operators
oc get co

# Monitor installation completion
./config/openshift-install --dir=./config/install wait-for install-complete

# Get cluster info
oc cluster-info
```

### Access the Cluster

After successful deployment:
1. **Kubeconfig**: Located at `./config/install/auth/kubeconfig`
2. **Console**: `https://console-openshift-console.apps.<cluster-domain>`
3. **Admin User**: kubeadmin (password in `./config/install/auth/kubeadmin-password`)

---

## Post-Deployment Configuration

After the cluster is running, you can apply additional configurations:

### 1. Setup Authentication
```bash
ansible-playbook -i ./environments/poc setup-authentication.yml \
  -e "servicePrincipalId=$servicePrincipalId" \
  -e "servicePrincipalKey=$servicePrincipalKey"
```

### 2. Setup Ingress Certificates
```bash
ansible-playbook -i ./environments/poc setup-ingress-cert.yml \
  -e "servicePrincipalId=$servicePrincipalId" \
  -e "servicePrincipalKey=$servicePrincipalKey"
```

### 3. Setup etcd Encryption
```bash
ansible-playbook -i ./environments/poc setup-etcd-encryption.yml \
  -e "servicePrincipalId=$servicePrincipalId" \
  -e "servicePrincipalKey=$servicePrincipalKey"
```

### 4. Configure Persistent Volumes
```bash
ansible-playbook -i ./environments/poc setup-ocp-azure-files-pv.yml \
  -e "servicePrincipalId=$servicePrincipalId" \
  -e "servicePrincipalKey=$servicePrincipalKey"
```

### 5. Setup ArgoCD (GitOps)
```bash
ansible-playbook -i ./environments/poc install-argocd.yml \
  -e "servicePrincipalId=$servicePrincipalId" \
  -e "servicePrincipalKey=$servicePrincipalKey"
```

### 6. Setup Common Domain DNS
```bash
ansible-playbook -i ./environments/poc install-common-domain-dns.yml \
  -e "servicePrincipalId=$servicePrincipalId" \
  -e "servicePrincipalKey=$servicePrincipalKey"
```

---

## Troubleshooting

### Common Issues

**Issue**: Bootstrap node fails to come up
- **Cause**: Ignition configs not properly generated
- **Solution**: Check `./config/install/bootstrap.ign` file permissions and content

**Issue**: Master nodes don't join the cluster
- **Cause**: Network connectivity or DNS issues
- **Solution**: Verify subnet IDs, DNS zones, and security groups allow required ports

**Issue**: Workers don't scale properly
- **Cause**: Machine-set configuration issues
- **Solution**: Check `99-openshift-cluster-api_worker-machineset.yaml` for correct subnet and image references

**Issue**: Storage not working
- **Cause**: Storage account credentials or encryption issues
- **Solution**: Verify Key Vault secrets and managed identity permissions

### Debug Commands

```bash
# Get deployment logs from Azure
az deployment group show -g <resource-group> -n <deployment-name> \
  --query properties.outputs

# Check VM provisioning state
az vm get-instance-view -g <resource-group> -n <vm-name> \
  --query instanceView.statuses

# Verify DNS resolution
nslookup api.<cluster-domain>
nslookup *.apps.<cluster-domain>

# Check OCP logs
oc logs -n openshift-cluster-version deployment/cluster-version-operator
```

---

## Scaling After Deployment

### Add More Worker Nodes

Edit the worker machineset:
```bash
oc edit machineset <worker-machineset-name> -n openshift-machine-api

# Change replicas field from 1 to desired number
# Example: replicas: 3
```

### Remove Worker Nodes

```bash
# Cordon the node (prevent new pods)
oc adm cordon <node-name>

# Drain the node (evacuate existing pods)
oc adm drain <node-name> --ignore-daemonsets --delete-emptydir-data

# Delete the machine
oc delete machine <machine-name> -n openshift-machine-api
```

---

## Cluster Destruction

To destroy the POC cluster when no longer needed:

```bash
# Method 1: Destroy entire resource group (fastest)
az group delete --name openshift-cluster-lab-poc-rg --yes --no-wait

# Method 2: Use openshift-install tool
./config/openshift-install --dir=./config/install destroy cluster
```

---

## Additional Resources

- [OpenShift UPI on Azure Documentation](https://docs.openshift.com/container-platform/latest/installing/installing_azure/installing-azure-user-provisioned.html)
- [Azure Resource Manager Templates](https://learn.microsoft.com/en-us/azure/azure-resource-manager/templates/)
- [Ansible Documentation](https://docs.ansible.com/)

---

## Summary

To create your 3 master + 1 worker POC cluster:

1. ✅ Configure `environments/poc/group_vars/all/all.yaml` with your Azure details
2. ✅ Ensure prerequisites (networks, DNS, Key Vault, service principal)
3. ✅ Create Azure DevOps pipeline or run Ansible playbook locally
4. ✅ Run `install-openshift-cluster.yml` targeting the poc environment
5. ✅ Monitor deployment progress (180-200 minutes)
6. ✅ Verify cluster with `oc get nodes` and `oc get co`
7. ✅ Run post-deployment playbooks as needed
8. ✅ Access cluster via kubeconfig and console

---

**Last Updated**: 2025-01-15
**OCP Version**: 4.18.26 (configurable)
**Node Configuration**: 3 Masters + 1 Worker
