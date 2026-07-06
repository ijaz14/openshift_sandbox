# 🚀 OCP POC Cluster - Executive Summary

## Current Status ✅

Your POC environment is **already configured** with exactly what you asked for:

```yaml
✅ Master Nodes:  3 replicas
✅ Worker Nodes:  1 replica
✅ Region:        australiaeast
✅ OCP Version:   4.18.26
```

**Location**: `environments/poc/group_vars/all/all.yaml`

---

## What You Have

### Available Pipelines in Your Repository

1. **`azure-pipelines-ose-setup.yml`** ← **MAIN CLUSTER CREATION**
   - Creates infrastructure and deploys OCP cluster
   - Currently has stages for: npd-dc1, npd-dc2, prd-dc1, prd-dc2
   - **Action**: Add POC stage to this file OR create new `azure-pipelines-poc-ose-setup.yml`

2. **`azure-pipelines-replace-master-setup.yml`** 
   - Replace failed master nodes (parameterized)

3. **`azure-pipelines-argocd-setup.yml`**
   - Deploy GitOps/ArgoCD after cluster is running

4. **`azure-pipelines-authentication.yml`**
   - Setup Azure AD authentication

5. **`azure-pipelines-ingress-setup.yml`**
   - Configure ingress certificates

6. **`azure-pipelines-etcd-encryption.yml`**
   - Enable etcd encryption

7. **`azure-pipelines-ocp-pv-sa.yml`**
   - Configure persistent volumes

8. **`azure-pipelines-common-domain-dns.yml`**
   - Setup DNS

### Available Playbooks (Ansible)

```
install-openshift-cluster.yml      ← Main playbook (runs 5 roles)
  ├─ initialise (downloads OCP, generates configs)
  ├─ storage-account-v2 (Azure storage setup)
  ├─ managed-identity (Azure identity setup)
  ├─ control-plane (deploys bootstrap + 3 masters)
  └─ workers (deploys 1 worker + 2 infra nodes)

setup-authentication.yml           ← Azure AD setup
setup-ingress-cert.yml             ← Cert management
setup-etcd-encryption.yml          ← Encryption
setup-ocp-azure-files-pv.yml       ← Persistent volumes
install-argocd.yml                 ← GitOps platform
install-common-domain-dns.yml      ← DNS setup
```

---

## 🎯 Exact Steps to Deploy Your 3 Master + 1 Worker POC Cluster

### Step 1: Create POC Pipeline (5 minutes)

Create file: **`azure-pipelines-poc-ose-setup.yml`**

```yaml
name: openshift-deployment-poc

trigger: none

stages:
  - stage: PocOpenshiftCluster
    displayName: POC OpenShift Cluster (3 Masters + 1 Worker)
    pool: pool-adha-hgw-poc-01-devops-agents
    jobs:
    - job: RunCLICommands
      timeoutInMinutes: 180
      steps:
      - task: AzureCLI@2
        displayName: Setup OpenShift cluster for POC
        inputs:
          azureSubscription: 'sc-poc-devops-azure-hgw-infra'
          addSpnToEnvironment: true
          scriptType: 'bash'
          scriptLocation: 'inlineScript'
          inlineScript: |
            ansible-playbook -i ./environments/poc install-openshift-cluster.yml \
              -e "servicePrincipalId=$servicePrincipalId" \
              -e "servicePrincipalKey=$servicePrincipalKey" \
              -v
```

### Step 2: Verify Prerequisites (10 minutes)

Ensure these exist in Azure:

- ✅ **Subscription**: cb00b36e-0b30-42cb-9702-3d22ebb7c0ae
- ✅ **Tenant**: 9ca86b59-ff12-402f-b44f-5532e5914c73
- ✅ **Service Principal**: With Contributor role
- ✅ **Resource Group**: openshift-cluster-lab-54mld-rg
- ✅ **Virtual Network**: With master and worker subnets
- ✅ **Key Vault**: kvadhahgwpoc01 with secrets:
  - `pipeline-openshift-pullsecret` (Red Hat pull secret from https://console.redhat.com/openshift/install)
  - `pipeline-openshift-kubeconfig` (post-install kubeconfig)
- ✅ **Service Connection**: `sc-poc-devops-azure-hgw-infra` in Azure DevOps

### Step 3: Execute Pipeline (180-220 minutes)

```bash
# In Azure DevOps:
1. Go to Pipelines → Create Pipeline
2. Select repository
3. Select "azure-pipelines-poc-ose-setup.yml"
4. Click "Run Pipeline"
5. Monitor execution in real-time

# Expected breakdown:
  - initialise role:            40-50 minutes
  - storage-account-v2 role:    20-30 minutes
  - managed-identity role:      10-15 minutes
  - control-plane role:         60-80 minutes
  - workers role:               30-40 minutes
  ────────────────────────────────────────
  Total:                        180-220 minutes
```

### Step 4: Verify Deployment (5-10 minutes)

```bash
# Get kubeconfig
export KUBECONFIG=./config/install/auth/kubeconfig

# List nodes (should show 6 total)
oc get nodes

# Expected output:
# NAME          STATUS   ROLES    AGE    VERSION
# master-0      Ready    master   10m    v1.27.x
# master-1      Ready    master   10m    v1.27.x
# master-2      Ready    master   10m    v1.27.x
# worker-0      Ready    worker   5m     v1.27.x
# infra-0       Ready    infra    5m     v1.27.x
# infra-1       Ready    infra    5m     v1.27.x

# Verify cluster operators
oc get clusteroperators

# Should show: All "Available: True"

# Get console URL
oc get route -n openshift-console console \
  -o jsonpath='https://{.spec.host}{"\n"}'

# Get admin password
cat ./config/install/auth/kubeadmin-password
```

### Step 5: Post-Deployment Setup (Optional, 30-60 minutes)

Choose what you need:

```bash
# Setup Azure AD authentication
ansible-playbook -i ./environments/poc setup-authentication.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"

# Setup persistent volumes
ansible-playbook -i ./environments/poc setup-ocp-azure-files-pv.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"

# Setup ArgoCD (GitOps)
ansible-playbook -i ./environments/poc install-argocd.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"

# Setup ingress certificates
ansible-playbook -i ./environments/poc setup-ingress-cert.yml \
  -e "servicePrincipalId=$SP_ID" \
  -e "servicePrincipalKey=$SP_KEY"
```

---

## 📊 Cluster Architecture

```
Azure Subscription
└── Resource Group: openshift-cluster-lab-54mld-rg
    └── Virtual Network: 10.16.0.0/16
        ├── Master Subnet: 10.16.0.0/24
        │   ├── MASTER-0 (Standard_D8s_v3, 8 vCPU, 32GB RAM)
        │   ├── MASTER-1 (Standard_D8s_v3, 8 vCPU, 32GB RAM)
        │   ├── MASTER-2 (Standard_D8s_v3, 8 vCPU, 32GB RAM)
        │   └── Load Balancers (API: 10.16.0.5, Apps: 10.16.0.6)
        │
        └── Worker Subnet: 10.16.1.0/24
            ├── WORKER-0 (Standard_D8s_v3, 8 vCPU, 32GB RAM)
            ├── INFRA-0 (Standard_D8s_v3, 8 vCPU, 32GB RAM) [auto-created]
            └── INFRA-1 (Standard_D8s_v3, 8 vCPU, 32GB RAM) [auto-created]

Network:
├── Pod Network: 12.126.0.0/14 (internal OCP)
├── Service Network: 172.60.0.0/16 (internal OCP)
└── Private DNS Zone: adha-hgw-lab-poc.delhealthlab.com
    ├── api.* → 10.16.0.5
    └── *.apps.* → 10.16.0.6

Storage:
├── adhapocstraccnt01 (bootstrap + general)
├── adhapocstraccnt02 (image registry)
└── Key Vault: kvadhahgwpoc01 (credentials, keys)
```

---

## 📈 Scaling & Management

### Add More Worker Nodes

After deployment:

```bash
# View current worker machineset
oc get machinesets -n openshift-machine-api

# Edit to scale
oc edit machineset <worker-machineset-name> -n openshift-machine-api
# Change: replicas: 1 → replicas: 3 (example)

# Watch nodes being created
oc get nodes -w
```

### Remove Worker Nodes

```bash
# Cordon (prevent new pods)
oc adm cordon <node-name>

# Drain (evacuate pods)
oc adm drain <node-name> --ignore-daemonsets --delete-emptydir-data

# Delete machine
oc delete machine <machine-name> -n openshift-machine-api
```

---

## 🔧 Troubleshooting

| Issue | Command to Check | Solution |
|-------|-----------------|----------|
| Bootstrap failed | `az vm get-instance-view -g <rg> -n bootstrap` | Check ignition config in storage |
| Masters not joining | `oc get nodes` | Verify DNS resolution and subnet connectivity |
| Worker stuck pending | `oc describe node <name>` | Check machine set configuration |
| Console not accessible | `oc get pods -n openshift-console` | Check console operator logs |

---

## 📚 Documentation Created for You

I've created 3 comprehensive guides in your repository root:

1. **`OCP_CLUSTER_SETUP_GUIDE_POC.md`** (500+ lines)
   - Complete step-by-step guide
   - Detailed configuration reference
   - Post-deployment playbooks
   - Troubleshooting guide

2. **`POC_QUICKSTART_DEPLOYMENT.md`** (400+ lines)
   - Quick execution steps
   - All pipeline options (Azure DevOps, local, manual)
   - Post-deployment verification
   - Available pipelines reference

3. **`OCP_ARCHITECTURE_REFERENCE.md`** (400+ lines)
   - Architecture diagrams
   - Component layout
   - Data flow during deployment
   - Networking overview
   - Deployment timeline

---

## ⏱️ Timeline

```
Total Time: ~3.5 hours from start to fully operational cluster

Preparation:        15 minutes (setup prerequisites)
Pipeline Run:       180-220 minutes (cluster deployment)
Verification:       5-10 minutes (confirm all nodes ready)
Post-Config:        30-60 minutes (optional setup tasks)
```

---

## 🚀 Quick Command Reference

```bash
# Start deployment
ansible-playbook -i ./environments/poc install-openshift-cluster.yml

# After deployment, access cluster
export KUBECONFIG=./config/install/auth/kubeconfig

# Check cluster status
oc cluster-info
oc get nodes
oc get co (cluster operators)

# Get console access
oc get route -n openshift-console console -o jsonpath='https://{.spec.host}'
cat ./config/install/auth/kubeadmin-password

# Scale workers to 3
oc scale machineset <name> --replicas=3 -n openshift-machine-api

# Delete cluster
az group delete --name openshift-cluster-lab-54mld-rg --yes --no-wait
```

---

## ✨ Your POC Environment Summary

| Parameter | Value |
|-----------|-------|
| **Cluster Name** | adha-hgw-lab-poc |
| **OCP Version** | 4.18.26 |
| **Master Nodes** | 3 (Standard_D8s_v3) ✅ |
| **Worker Nodes** | 1 (Standard_D8s_v3) ✅ |
| **Infra Nodes** | 2 (auto-created) |
| **Resource Group** | openshift-cluster-lab-54mld-rg |
| **Network** | 10.16.0.0/16 |
| **Base Domain** | delhealthlab.com |
| **Pod Network** | 12.126.0.0/14 |
| **Service Network** | 172.60.0.0/16 |
| **Subscription** | cb00b36e-0b30-42cb-9702-3d22ebb7c0ae |
| **Region** | australiaeast |

---

## 🎬 Next Steps

1. ✅ Verify all prerequisites exist (Key Vault, networks, service principal)
2. ✅ Create `azure-pipelines-poc-ose-setup.yml` pipeline file
3. ✅ Run pipeline via Azure DevOps (or locally)
4. ✅ Monitor execution (180-220 minutes)
5. ✅ Verify cluster with `oc get nodes` command
6. ✅ Access console using provided credentials
7. ✅ Run post-deployment playbooks as needed

---

**Everything is ready! Your infrastructure configuration is in place. Just execute the pipeline and your 3 master + 1 worker POC cluster will be deployed! 🎉**
