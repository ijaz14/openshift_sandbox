# OCP POC Deployment - Visual Flow Guide

## 🎯 One-Page Quick Reference

```
YOUR GOAL: Create 3 Master + 1 Worker OCP Cluster in POC Environment

┌─────────────────────────────────────────────────────────────────┐
│                 YOU ARE HERE (READY TO DEPLOY!)                 │
│                                                                 │
│  ✅ POC environment variables configured                         │
│  ✅ master_replicas: 3                                          │
│  ✅ worker_replicas: 1                                          │
│  ✅ All playbooks available                                     │
│  ✅ All pipeline templates available                            │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│                    DEPLOYMENT OPTIONS                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  Option 1: Azure DevOps Pipeline (RECOMMENDED)                 │
│  ├─ Create: azure-pipelines-poc-ose-setup.yml                  │
│  ├─ Run: Pipeline → Run Pipeline button                        │
│  └─ Duration: 180-220 minutes                                  │
│                                                                 │
│  Option 2: Local Execution (DevOps Agent)                      │
│  ├─ Command: ansible-playbook -i ./environments/poc            │
│  │           install-openshift-cluster.yml                     │
│  └─ Duration: 180-220 minutes                                  │
│                                                                 │
│  Option 3: Manual Role Execution (Advanced)                    │
│  ├─ Run each role sequentially                                 │
│  └─ Duration: 180-220 minutes                                  │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│              PIPELINE EXECUTION PHASES                          │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  [Phase 1] Initialization (40-50 min)                          │
│  └─ Download OCP 4.18.26                                       │
│  └─ Generate configs for 3 master + 1 worker                   │
│  └─ Create manifests (DNS, ingress, network)                   │
│  └─ Generate ignition files (bootstrap.ign, master.ign)        │
│                                                                 │
│  [Phase 2] Infrastructure Setup (30-45 min)                    │
│  └─ Create storage accounts                                    │
│  └─ Create managed identity                                    │
│  └─ Setup disk encryption                                      │
│                                                                 │
│  [Phase 3] Control Plane Deployment (60-80 min)                │
│  ├─ Create Load Balancers (API + Apps)                         │
│  ├─ Create DNS records in private zone                         │
│  ├─ Create RHCOS image from VHD                                │
│  ├─ Deploy bootstrap node (temporary)                          │
│  ├─ Deploy 3 Master nodes                                      │
│  ├─ Wait for masters to be ready                               │
│  └─ Delete bootstrap node                                      │
│                                                                 │
│  [Phase 4] Worker Node Deployment (30-40 min)                  │
│  ├─ Deploy 1 Worker node                                       │
│  ├─ Deploy 2 Infrastructure nodes (auto)                       │
│  ├─ Configure image registry storage                           │
│  ├─ Apply machine sets                                         │
│  └─ Wait for cluster completion                                │
│                                                                 │
│  Total: 180-220 minutes                                        │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│            SUCCESSFUL DEPLOYMENT LOOKS LIKE THIS                │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  $ oc get nodes                                                │
│                                                                 │
│  NAME          STATUS   ROLES          AGE    VERSION           │
│  master-0      Ready    master         10m    v1.27.x          │
│  master-1      Ready    master         10m    v1.27.x          │
│  master-2      Ready    master         10m    v1.27.x          │
│  worker-0      Ready    worker         5m     v1.27.x          │
│  infra-0       Ready    infra          5m     v1.27.x          │
│  infra-1       Ready    infra          5m     v1.27.x          │
│                                                                 │
│  $ oc get clusteroperators                                     │
│  All operators: "Available: True" ✅                           │
│                                                                 │
│  $ oc get route -n openshift-console console                   │
│  console   https://console-openshift-console.apps...           │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│              WHAT GETS CREATED IN AZURE                         │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  Resource Group: openshift-cluster-lab-54mld-rg                │
│  ├─ 6 Virtual Machines                                         │
│  │  ├─ master-0, master-1, master-2 (Standard_D8s_v3)          │
│  │  ├─ worker-0 (Standard_D8s_v3)                              │
│  │  └─ infra-0, infra-1 (Standard_D8s_v3, auto-created)        │
│  │                                                             │
│  ├─ Load Balancers                                             │
│  │  ├─ Internal LB for API (10.16.0.5)                         │
│  │  └─ Internal LB for Apps (10.16.0.6)                        │
│  │                                                             │
│  ├─ Network Interfaces (6x)                                    │
│  ├─ Managed Disks (OS + data disks for each VM)                │
│  ├─ Availability Sets (for HA)                                 │
│  └─ Network Security Groups                                    │
│                                                                 │
│  Storage Accounts:                                             │
│  ├─ adhapocstraccnt01 (bootstrap, general)                     │
│  └─ adhapocstraccnt02 (image registry)                         │
│                                                                 │
│  Key Vault: kvadhahgwpoc01                                     │
│  ├─ Secrets: pull-secret, kubeconfig                           │
│  └─ Keys: CMK for encryption                                   │
│                                                                 │
│  DNS Zone: adha-hgw-lab-poc.delhealthlab.com                   │
│  ├─ api.adha-hgw-lab-poc... → 10.16.0.5                        │
│  └─ *.apps.adha-hgw-lab-poc... → 10.16.0.6                     │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│            INSIDE THE CLUSTER (POST-DEPLOYMENT)                │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  Master Nodes (3x):                                            │
│  ├─ etcd (distributed key-value store) - 3 instances          │
│  ├─ Kubernetes API Server - 3 instances                       │
│  ├─ Kubernetes Controller Manager - 3 instances              │
│  ├─ Kubernetes Scheduler - 3 instances                       │
│  └─ kube-proxy, kubelet, etc.                                 │
│                                                                 │
│  Worker Node (1x):                                             │
│  ├─ kubelet (node agent)                                       │
│  ├─ cri-o (container runtime)                                 │
│  ├─ kube-proxy                                                 │
│  └─ Ready to run user workloads                               │
│                                                                 │
│  Infrastructure Nodes (2x):                                    │
│  ├─ Ingress Controller                                         │
│  ├─ Image Registry                                             │
│  ├─ Monitoring stack                                           │
│  └─ Logging stack                                              │
│                                                                 │
│  Networks:                                                      │
│  ├─ Pod Network: 12.126.0.0/14 (internal)                     │
│  ├─ Service Network: 172.60.0.0/16 (internal)                │
│  └─ Machine Network: 10.16.0.0/16 (Azure)                     │
│                                                                 │
│  Storage:                                                       │
│  ├─ etcd Persistent Storage (3x, separate disks)              │
│  ├─ Image Registry Backend (Azure Files)                       │
│  └─ Available for PVCs                                         │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│            POST-DEPLOYMENT NEXT STEPS                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  Step 1: Verify Cluster                                        │
│  └─ oc get nodes (all 6 should be Ready)                       │
│  └─ oc get clusteroperators (all Available: True)              │
│                                                                 │
│  Step 2: Access Console                                        │
│  └─ Get URL: oc get route -n openshift-console console        │
│  └─ Get password: cat ./config/install/auth/kubeadmin-password │
│  └─ Login at: https://console-openshift-console.apps...       │
│                                                                 │
│  Step 3: Optional Post-Config Playbooks                        │
│  └─ setup-authentication.yml (Azure AD)                        │
│  └─ setup-ocp-azure-files-pv.yml (Persistent Volumes)         │
│  └─ install-argocd.yml (GitOps)                               │
│  └─ setup-ingress-cert.yml (Certificates)                     │
│                                                                 │
│  Step 4: Scale Workers (if needed)                             │
│  └─ oc scale machineset worker-0 --replicas=3 -n              │
│     openshift-machine-api                                      │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

---

## 📋 Pre-Deployment Checklist

```
BEFORE YOU START DEPLOYMENT:

□ Verify Azure Subscription Access
  └─ Subscription ID: cb00b36e-0b30-42cb-9702-3d22ebb7c0ae
  └─ Role: Contributor or Owner

□ Verify Service Principal Exists
  └─ Has Contributor role on subscription
  └─ Credentials available (Client ID + Secret)

□ Verify Resource Group Exists
  └─ Name: openshift-cluster-lab-54mld-rg

□ Verify Virtual Network
  └─ Name: openshift-cluster-lab-54mld-vnet
  └─ CIDR: 10.16.0.0/16
  └─ Master Subnet: 10.16.0.0/24
  └─ Worker Subnet: 10.16.1.0/24

□ Verify Private DNS Zone
  └─ Name: adha-hgw-lab-poc.delhealthlab.com
  └─ Linked to VNet

□ Verify Key Vault Exists
  └─ Name: kvadhahgwpoc01
  └─ Secret: pipeline-openshift-pullsecret (Red Hat pull secret)
  └─ Secret: pipeline-openshift-kubeconfig
  └─ Key: CMK for disk encryption

□ Verify Azure DevOps Setup
  └─ Service Connection: sc-poc-devops-azure-hgw-infra
  └─ Agent Pool: pool-adha-hgw-poc-01-devops-agents
  └─ Repository: with all playbooks and roles

□ Verify Repository Files
  └─ install-openshift-cluster.yml (main playbook)
  └─ All roles present (initialise, storage-account-v2, etc.)
  └─ environments/poc/group_vars/all/all.yaml configured

□ Verify Network Requirements
  └─ Master subnet IPs: 10.16.0.10-12
  └─ Worker subnet IPs: 10.16.1.10-12
  └─ Load Balancer IPs: 10.16.0.5-6 available
  └─ No IP address conflicts

✅ All checks passed? Ready to deploy!
```

---

## 🎬 Execution Checklist

```
DURING DEPLOYMENT:

Phase 1: Initialization (40-50 minutes)
  ✓ Download OpenShift installer 4.18.26
  ✓ Generate install-config.yaml
  ✓ Create manifests
  ✓ Generate ignition files
  → Watch: Pipeline logs for any download/generation errors

Phase 2: Infrastructure (30-45 minutes)
  ✓ Create storage accounts
  ✓ Create managed identity
  ✓ Setup encryption
  → Watch: Resource group in Azure portal for resources appearing

Phase 3: Control Plane (60-80 minutes)
  ✓ Create Load Balancers
  ✓ Create DNS records
  ✓ Create RHCOS image
  ✓ Bootstrap VM creation and startup
  ✓ Master VMs creation and startup
  ✓ Wait for masters to be ready (10-15 min each)
  ✓ Bootstrap cleanup
  → Watch: VMs appearing and starting in Azure portal

Phase 4: Workers (30-40 minutes)
  ✓ Worker VM creation and startup
  ✓ Infrastructure nodes auto-deployment
  ✓ Configure storage
  ✓ Wait for cluster completion
  → Watch: All 6 nodes reaching "Ready" state

Final: Verification (5-10 minutes)
  ✓ All 6 nodes in Ready state
  ✓ All cluster operators in Available state
  ✓ Console URL accessible
```

---

## 📊 Resource Sizing

```
Deployed VMs:
┌────────────┬─────────────────┬─────────┬────────────┐
│ Node Type  │ VM SKU          │ vCPU    │ Memory     │
├────────────┼─────────────────┼─────────┼────────────┤
│ Master-0   │ Standard_D8s_v3 │ 8 cores │ 32 GB     │
│ Master-1   │ Standard_D8s_v3 │ 8 cores │ 32 GB     │
│ Master-2   │ Standard_D8s_v3 │ 8 cores │ 32 GB     │
│ Worker-0   │ Standard_D8s_v3 │ 8 cores │ 32 GB     │
│ Infra-0    │ Standard_D8s_v3 │ 8 cores │ 32 GB     │
│ Infra-1    │ Standard_D8s_v3 │ 8 cores │ 32 GB     │
├────────────┼─────────────────┼─────────┼────────────┤
│ TOTAL      │ 6 VMs           │ 48 cores│ 192 GB    │
└────────────┴─────────────────┴─────────┴────────────┘

Disks per VM: ~250 GB OS disk + data disks
Total Storage: ~2 TB

Networking:
- Public IP: 0 (private deployment)
- Internal LBs: 2
- NICs: 6
- NSGs: 1+

Estimated Monthly Cost (Azure US East pricing):
- 6x Standard_D8s_v3 (730 hours): ~$2,000
- 2 TB managed disks: ~$400
- LBs, storage, egress: ~$500
- TOTAL: ~$2,900/month
```

---

## 🔍 Monitoring During Deployment

```
Keep tabs on these while waiting:

Azure Portal Views:
✓ Resource Group → Resources (watch VMs being created)
✓ Virtual Machines → Status (watch startup progress)
✓ Storage Accounts → Containers (watch bootstrap files upload)
✓ Key Vaults → Secrets (verify accessible)

Pipeline Logs:
✓ Ansible playbook stdout/stderr
✓ Azure CLI commands and responses
✓ Role execution timing
✓ Error messages (if any)

Commands to Run (after partial deployment):
# Check which VMs exist
az vm list -g openshift-cluster-lab-54mld-rg -o table

# Check provisioning state
az vm get-instance-view -g openshift-cluster-lab-54mld-rg -n master-0

# Verify DNS records
az network private-dns record-set a list \
  -g <rg> -z adha-hgw-lab-poc.delhealthlab.com

# Check storage accounts
az storage account list -g openshift-cluster-lab-54mld-rg
```

---

## 🎯 Success Criteria

Your deployment is successful when:

✅ Pipeline completes without errors
✅ `oc get nodes` shows 6 nodes in "Ready" state
   - 3 masters
   - 1 worker
   - 2 infrastructure nodes
✅ `oc get clusteroperators` shows all "Available: True"
✅ Console URL accessible and responsive
✅ kubeadmin login works
✅ No failing pods in default namespaces

```
Final Command to Verify:
$ oc get nodes
NAME          STATUS   ROLES          AGE    VERSION
master-0      Ready    master         10m    v1.27.x
master-1      Ready    master         10m    v1.27.x
master-2      Ready    master         10m    v1.27.x
worker-0      Ready    worker         5m     v1.27.x
infra-0       Ready    infra          5m     v1.27.x
infra-1       Ready    infra          5m     v1.27.x

If this looks good → 🎉 DEPLOYMENT SUCCESSFUL!
```

---

**You're ready to deploy! Create the pipeline file and run it.** 🚀
