# Quick Start: OCP POC Cluster Deployment (3 Masters + 1 Worker)

## Current POC Configuration Status ✅

Your `environments/poc/group_vars/all/all.yaml` is **already configured** with:

```yaml
master_replicas: 3          # ✅ 3 Master nodes
worker_replicas: 1          # ✅ 1 Worker node
master_compute_type: Standard_D8s_v3
worker_compute_type: Standard_D8s_v3
```

---

## Quick Execution Steps

### Option 1: Run via Azure DevOps Pipeline

1. **Open Azure DevOps Project**
   - Navigate to your project → Pipelines

2. **Create/Use Pipeline: `azure-pipelines-ose-setup.yml`**
   - This pipeline currently runs for npd-dc1, npd-dc2, prd-dc1, prd-dc2
   - **For POC deployment**, you need to modify or create a new stage

3. **Create POC Pipeline (Recommended)**
   - Create file: `azure-pipelines-poc-ose-setup.yml`
   - Copy the template below:

```yaml
name: openshift-deployment-poc

trigger: none

stages:
  - stage: PocOpenshiftSetup
    displayName: POC OpenShift Cluster Setup
    pool: pool-adha-hgw-poc-01-devops-agents
    jobs:
    - job: RunCLICommands
      timeoutInMinutes: 180
      steps:
      - task: AzureCLI@2
        displayName: Setup OpenShift cluster for POC
        name: setup_openshift_cluster_poc
        inputs:
          azureSubscription: 'sc-poc-devops-azure-hgw-infra'
          addSpnToEnvironment: true
          scriptType: 'bash'
          scriptLocation: 'inlineScript'
          inlineScript: |
            echo "Starting POC OCP Cluster Deployment"
            echo "Configuration: 3 Masters + 1 Worker Node"
            ansible-playbook -i ./environments/poc install-openshift-cluster.yml \
              -e "servicePrincipalId=$servicePrincipalId" \
              -e "servicePrincipalKey=$servicePrincipalKey" \
              -v
```

4. **Execute Pipeline**
   - Click "Run Pipeline"
   - Select correct branch (main/develop)
   - Monitor execution in Azure DevOps UI
   - **Expected Duration**: 180-220 minutes

5. **Monitor Deployment**
   - Watch pipeline logs in real-time
   - Each role execution will be logged:
     - initialise (40-50 min) - Downloads OCP installer, creates configs
     - storage-account-v2 (20-30 min) - Sets up Azure storage
     - managed-identity (10-15 min) - Creates Azure managed identities
     - control-plane (60-80 min) - Deploys bootstrap and 3 master nodes
     - workers (30-40 min) - Deploys 1 worker node and completes cluster

---

### Option 2: Run Locally from DevOps Agent

```bash
# SSH into POC DevOps Agent
ssh azureuser@<poc-agent-ip>

# Navigate to repo
cd /path/to/azure-redhat-ocp-upi-deployment

# Run Ansible playbook
ansible-playbook -i ./environments/poc install-openshift-cluster.yml \
  -e "servicePrincipalId=<YOUR_SP_CLIENT_ID>" \
  -e "servicePrincipalKey=<YOUR_SP_SECRET>" \
  -v

# Or with verbosity for detailed debugging
ansible-playbook -i ./environments/poc install-openshift-cluster.yml \
  -e "servicePrincipalId=<YOUR_SP_CLIENT_ID>" \
  -e "servicePrincipalKey=<YOUR_SP_SECRET>" \
  -vvv
```

---

### Option 3: Manual Step-by-Step Execution

Run individual roles in sequence:

```bash
# 1. Initialize cluster configuration
ansible-playbook -i ./environments/poc \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY" \
  -e "role_path=$(pwd)/roles/initialise" \
  roles/initialise/tasks/main.yml

# 2. Setup storage
ansible-playbook -i ./environments/poc \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY" \
  -e "role_path=$(pwd)/roles/storage-account-v2" \
  roles/storage-account-v2/tasks/main.yml

# 3. Setup managed identity
ansible-playbook -i ./environments/poc \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY" \
  -e "role_path=$(pwd)/roles/managed-identity" \
  roles/managed-identity/tasks/main.yml

# 4. Deploy control plane (bootstrap + 3 masters)
ansible-playbook -i ./environments/poc \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY" \
  -e "role_path=$(pwd)/roles/control-plane" \
  roles/control-plane/tasks/main.yml

# 5. Deploy workers (1 worker node)
ansible-playbook -i ./environments/poc \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY" \
  -e "role_path=$(pwd)/roles/workers" \
  roles/workers/tasks/main.yml
```

---

## Post-Deployment Verification

### 1. Check Cluster Health

```bash
# Set kubeconfig
export KUBECONFIG=./config/install/auth/kubeconfig

# List all nodes (should show 3 masters + 1 worker + 2 infra)
oc get nodes
# Expected output:
# NAME                      STATUS   ROLES    AGE    VERSION
# master-0                   Ready    master   5m     v1.27.x
# master-1                   Ready    master   5m     v1.27.x
# master-2                   Ready    master   5m     v1.27.x
# worker-0                   Ready    worker   3m     v1.27.x
# infra-0                    Ready    infra    3m     v1.27.x
# infra-1                    Ready    infra    3m     v1.27.x

# Check nodes by role
oc get nodes -L node-role.kubernetes.io/master,node-role.kubernetes.io/worker

# Check cluster operators (should be "Available" for all)
oc get clusteroperators
# Expected: All operators should show "Available: True"

# Check cluster version
oc get clusterversion

# Check API server health
oc cluster-info

# Get cluster console URL
oc get route -n openshift-console console -o jsonpath='https://{.spec.host}{"\n"}'
```

### 2. Access OpenShift Console

```bash
# Get kubeadmin password
cat ./config/install/auth/kubeadmin-password

# Console URL (from above command output)
https://console-openshift-console.apps.<cluster-domain>/

# Login with:
# Username: kubeadmin
# Password: <output from password file>
```

### 3. Check Storage Configuration

```bash
# Verify image registry storage
oc get configs.imageregistry.operator.openshift.io/cluster \
  -o jsonpath='{.spec.storage}' | jq

# Check storage classes
oc get storageclasses

# Verify worker machine set
oc get machinesets -n openshift-machine-api
```

---

## Running Post-Deployment Playbooks

After cluster is operational (can take 15-30 min):

### Setup Authentication (Azure AD)
```bash
ansible-playbook -i ./environments/poc setup-authentication.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"
```

### Setup Ingress Certificates
```bash
ansible-playbook -i ./environments/poc setup-ingress-cert.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"
```

### Configure etcd Encryption
```bash
ansible-playbook -i ./environments/poc setup-etcd-encryption.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"
```

### Setup Persistent Volumes (Azure Files)
```bash
ansible-playbook -i ./environments/poc setup-ocp-azure-files-pv.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"
```

### Install ArgoCD (GitOps)
```bash
ansible-playbook -i ./environments/poc install-argocd.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"
```

---

## Troubleshooting During Deployment

### Monitor Real-time Logs

```bash
# On DevOps agent, monitor Ansible execution
tail -f ansible-playbook.log

# Check Azure deployments
az deployment group list -g openshift-cluster-lab-54mld-rg \
  --query "[].{name:name, state:properties.provisioningState}"

# Check VM provisioning
az vm get-instance-view -g openshift-cluster-lab-54mld-rg -n <vm-name> \
  --query instanceView.statuses
```

### Common Issues & Solutions

| Issue | Cause | Solution |
|-------|-------|----------|
| Bootstrap fails to create | Ignition files not generated | Check `./config/install/bootstrap.ign` exists and is valid |
| Masters don't join | Network/DNS issues | Verify subnet IDs, DNS zone records, security group rules |
| Worker node stuck | Machine set misconfiguration | Check `99-openshift-cluster-api_worker-machineset.yaml` |
| Storage account fails | Name collision | Use globally unique storage account name |
| Policy assignment fails | Missing permissions | Ensure Service Principal has Contributor role |

### Debug Commands

```bash
# View Azure deployment errors
az deployment group show -g openshift-cluster-lab-54mld-rg \
  -n <deployment-name> --query properties.error

# Check cluster operator status
oc describe clusteroperator <operator-name>

# View pod logs
oc logs -n openshift-cluster-version deployment/cluster-version-operator

# SSH into master node (if needed)
ssh -i ~/.ssh/id_rsa core@10.16.x.x
```

---

## Summary of Available Pipelines

| Pipeline File | Stages | Used For |
|--------------|--------|----------|
| `azure-pipelines-ose-setup.yml` | NPD-DC1, NPD-DC2, PRD-DC1, PRD-DC2 | Initial cluster creation |
| `azure-pipelines-replace-master-setup.yml` | Master node replacement (parameters) | Replacing failed masters |
| `azure-pipelines-authentication.yml` | For each environment | Azure AD integration |
| `azure-pipelines-ingress-setup.yml` | For each environment | Ingress configuration |
| `azure-pipelines-etcd-encryption.yml` | For each environment | Enable etcd encryption |
| `azure-pipelines-ocp-pv-sa.yml` | For each environment | PV storage setup |
| `azure-pipelines-argocd-setup.yml` | For each environment | ArgoCD/GitOps setup |
| `azure-pipelines-common-domain-dns.yml` | For each environment | DNS setup |

---

## Next Steps After POC Cluster Ready

1. ✅ Verify all nodes are "Ready"
2. ✅ Run post-deployment playbooks for your use case
3. ✅ Scale worker nodes if needed: `oc scale machineset <name> --replicas=3 -n openshift-machine-api`
4. ✅ Deploy applications
5. ✅ Configure monitoring/logging
6. ✅ Setup backup/disaster recovery

---

## Cleanup (If Needed)

```bash
# Destroy entire cluster and resources
az group delete --name openshift-cluster-lab-54mld-rg --yes --no-wait

# Or use openshift-install tool
./config/openshift-install --dir=./config/install destroy cluster
```

---

## Key Configuration Values for POC

```yaml
# Current POC Configuration
Cluster Name:              adha-hgw-lab-poc
OCP Version:               4.18.26
Master Nodes:              3 (Standard_D8s_v3)
Worker Nodes:              1 (Standard_D8s_v3) - scalable
Subscription ID:           cb00b36e-0b30-42cb-9702-3d22ebb7c0ae
Resource Group:            openshift-cluster-lab-54mld-rg
Region:                    australiaeast
Network CIDR:              10.16.0.0/16
Pod Network:               12.126.0.0/14
Service Network:           172.60.0.0/16
Base Domain:               delhealthlab.com
```

---

**Ready to deploy? Start with Option 1 (Azure DevOps Pipeline) for automated execution!**
