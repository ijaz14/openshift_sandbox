# OCP POC Cluster - Architecture & Pipeline Reference

## End-to-End Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────────┐
│                      Azure DevOps Pipeline                              │
│                  (azure-pipelines-poc-ose-setup.yml)                    │
└─────────────────────────────────────────────────────────────────────────┘
                                    ↓
        ┌───────────────────────────────────────────────────────┐
        │     Ansible Playbook: install-openshift-cluster.yml   │
        │            (Entry point for deployment)               │
        └───────────────────────────────────────────────────────┘
                                    ↓
        ┌─────────────────────────────────────────────────────────────┐
        │                    Sequential Roles                         │
        ├─────────────────────────────────────────────────────────────┤
        │ 1. initialise                                               │
        │    - Download OCP installer (4.18.26)                       │
        │    - Generate install-config.yaml (3 master, 1 worker)      │
        │    - Create manifests (DNS, ingress, network)               │
        │    - Generate ignition configs for all nodes                │
        │    Duration: 40-50 minutes                                  │
        ├─────────────────────────────────────────────────────────────┤
        │ 2. storage-account-v2                                        │
        │    - Create Azure storage accounts                          │
        │    - Setup bootstrap container                              │
        │    - Setup image registry                                   │
        │    Duration: 20-30 minutes                                  │
        ├─────────────────────────────────────────────────────────────┤
        │ 3. managed-identity                                          │
        │    - Create Azure managed identity                          │
        │    - Configure RBAC permissions                             │
        │    - Setup disk encryption                                  │
        │    Duration: 10-15 minutes                                  │
        ├─────────────────────────────────────────────────────────────┤
        │ 4. control-plane                                             │
        │    - Create Load Balancers (API + Apps)                     │
        │    - Create DNS records                                     │
        │    - Create RHCOS image                                     │
        │    - Deploy bootstrap node (temporary)                      │
        │    - Deploy 3 Master nodes                                  │
        │    Duration: 60-80 minutes                                  │
        ├─────────────────────────────────────────────────────────────┤
        │ 5. workers                                                   │
        │    - Deploy 1 Worker node                                   │
        │    - Apply machine-sets (workers & infra)                   │
        │    - Configure image registry storage                       │
        │    - Wait for cluster completion                            │
        │    Duration: 30-40 minutes                                  │
        └─────────────────────────────────────────────────────────────┘
                                    ↓
                    ✅ OCP Cluster Ready for Use
```

---

## Component Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│                        Azure Subscription                            │
│  (cb00b36e-0b30-42cb-9702-3d22ebb7c0ae)                            │
├──────────────────────────────────────────────────────────────────────┤
│                                                                      │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │ Networking (vnet-adha-hgw-poc-vnet)                        │   │
│  │ ─────────────────────────────────────────────────────────── │   │
│  │                                                             │   │
│  │ ┌─────────────────────────────────────────────────────┐    │   │
│  │ │ Master Subnet: 10.16.0.0/24                         │    │   │
│  │ │ ┌──────────┐  ┌──────────┐  ┌──────────┐           │    │   │
│  │ │ │ MASTER-0 │  │ MASTER-1 │  │ MASTER-2 │           │    │   │
│  │ │ │ 10.16.0.x│  │ 10.16.0.x│  │ 10.16.0.x│ (Std_D8)  │    │   │
│  │ │ └──────────┘  └──────────┘  └──────────┘           │    │   │
│  │ │                                                     │    │   │
│  │ │ ┌─────────────────────────────────────────────┐   │    │   │
│  │ │ │  Internal Load Balancer: 10.16.0.5 (API)   │   │    │   │
│  │ │ │  Internal Load Balancer: 10.16.0.6 (Apps)  │   │    │   │
│  │ │ └─────────────────────────────────────────────┘   │    │   │
│  │ └─────────────────────────────────────────────────────┘    │   │
│  │                      ↓                                      │   │
│  │ ┌─────────────────────────────────────────────────────┐    │   │
│  │ │ Worker Subnet: 10.16.1.0/24                        │    │   │
│  │ │ ┌──────────┐  ┌──────────┐  ┌──────────┐           │    │   │
│  │ │ │ WORKER-0 │  │ INFRA-0  │  │ INFRA-1  │           │    │   │
│  │ │ │ 10.16.1.x│  │ 10.16.1.x│  │ 10.16.1.x│ (Std_D8)  │    │   │
│  │ │ └──────────┘  └──────────┘  └──────────┘           │    │   │
│  │ └─────────────────────────────────────────────────────┘    │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                                                                      │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │ Resource Group: openshift-cluster-lab-54mld-rg             │   │
│  │ ─────────────────────────────────────────────────────────── │   │
│  │ • 6 VMs (3 masters + 1 worker + 2 infra)                   │   │
│  │ • 1 Bootstrap VM (temporary, deleted after install)        │   │
│  │ • Load Balancers                                           │   │
│  │ • Network Interfaces                                       │   │
│  │ • Managed Disks                                            │   │
│  │ • Availability Sets                                        │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                                                                      │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │ Storage: adhapocstraccnt01 / adhapocstraccnt02             │   │
│  │ ─────────────────────────────────────────────────────────── │   │
│  │ • Bootstrap ignition configs                               │   │
│  │ • RHCOS image (VHD)                                         │   │
│  │ • Image Registry data                                       │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                                                                      │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │ Key Vault: kvadhahgwpoc01                                  │   │
│  │ ─────────────────────────────────────────────────────────── │   │
│  │ Secrets:                                                    │   │
│  │ • pipeline-openshift-pullsecret (Red Hat pull secret)      │   │
│  │ • pipeline-openshift-kubeconfig (cluster kubeconfig)       │   │
│  │                                                             │   │
│  │ Keys:                                                       │   │
│  │ • CMK for disk encryption (DES)                            │   │
│  │ • SA encryption key                                        │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                                                                      │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │ Private DNS Zone: adha-hgw-lab-poc.delhealthlab.com        │   │
│  │ ─────────────────────────────────────────────────────────── │   │
│  │ A records:                                                  │   │
│  │ • api.* → 10.16.0.5 (API LB)                               │   │
│  │ • *.apps.* → 10.16.0.6 (Apps LB)                           │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                                                                      │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │ Managed Identity: uai-adha-hgw-poc-ocp-infra              │   │
│  │ ─────────────────────────────────────────────────────────── │   │
│  │ • Used by OCP for Azure API calls                          │   │
│  │ • Assigned to cluster VMs                                  │   │
│  │ • Roles: Contributor (on subscription)                     │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

---

## Data Flow During Deployment

```
Step 1: Configuration
─────────────────────
    DevOps Pipeline
           ↓
    Read environments/poc/group_vars/all/all.yaml
           ↓
    Retrieve secrets from Key Vault:
    • Pull secret
    • Service principal credentials
           ↓
    Azure CLI login using Service Principal


Step 2: Initialization
──────────────────────
    Download OCP Installer (4.18.26)
           ↓
    Generate install-config.yaml:
    • Cluster Name: adha-hgw-lab-poc
    • Master Replicas: 3
    • Worker Replicas: 1
    • Subnet IDs from variables
           ↓
    Create Manifests:
    • DNS config
    • Ingress controller
    • Network policies
           ↓
    Generate Ignition Configs:
    • bootstrap.ign (temporary bootstrap node)
    • master.ign (for 3 master nodes)
    • worker.ign (for worker nodes)


Step 3: ARM Template Deployments
─────────────────────────────────
    Templates used (from roles/control-plane/files/):
    
    1. arm_ocp_lb_dns_availset.json
       → Creates: Load Balancers, Availability Sets
    
    2. arm_ocp_dns_record_set.json
       → Creates: DNS A records in private DNS zone
    
    3. arm_ocp_image.json
       → Creates: RHCOS image from VHD
    
    4. arm_ocp_bootstrap.json
       → Creates: Bootstrap VM with ignition config
    
    5. arm_ocp_masters.json
       → Creates: 3 Master VMs with ignition config


Step 4: Node Provisioning
──────────────────────
    Bootstrap Node:
    - RHCOS OS
    - Ignition config: bootstrap.ign
    - Network: Master subnet
    - Role: Bootstrap (temporary)
    - Lifecycle: Deleted after masters are ready
           ↓
    Master Nodes (3x):
    - RHCOS OS
    - Ignition config: master.ign
    - Network: Master subnet
    - Components:
      • etcd (distributed key-value store)
      • Kubernetes API server
      • Kubernetes Controller Manager
      • Kubernetes Scheduler
           ↓
    Worker Node:
    - RHCOS OS
    - Ignition config: worker.ign
    - Network: Worker subnet
    - Components:
      • kubelet
      • container runtime (cri-o)


Step 5: Cluster Bootstrap
──────────────────────────
    Bootstrap node runs:
    1. Retrieves bootstrap ignition from storage account
    2. Downloads Kubernetes binaries
    3. Starts temporary control plane
    4. Waits for etcd to form from master nodes
    5. Masters join cluster
    6. Triggers master kubelets to start
           ↓
    Masters become "Ready" (takes 10-15 min per node)
           ↓
    Bootstrap node no longer needed → Deleted


Step 6: Cluster Initialization
───────────────────────────────
    Cluster operators start:
    • cluster-version-operator
    • machine-api-operator
    • kube-apiserver-operator
    • kube-scheduler-operator
    • kube-controller-manager-operator
    • etcd-operator
    • kube-proxy
    • coredns
    • kubelet-serving-ca-injector
           ↓
    Worker node/Infra nodes:
    1. Machine API creates machines
    2. Machines scaled via machinesets
    3. Nodes join cluster
    4. Kubelet registers with API server


Step 7: Storage Configuration
──────────────────────────────
    Image Registry:
    - Operator creates registry pod
    - Storage backend: Azure storage account
    - Storage class provisioned
    - Registry becomes "Ready"
           ↓
    Applications can now create PVCs


Step 8: Finalization
────────────────────
    Wait for all operators to become "Available"
    Installation considered complete when:
    • 6 nodes (3 masters + 1 worker + 2 infra) are Ready
    • All cluster operators are Available
    • API server responding to requests
    • Console accessible
```

---

## Role Responsibilities Summary

| Role | Responsibility | Key Tasks |
|------|-----------------|-----------|
| **initialise** | Prepare OCP installation | Download installer, generate configs, create manifests, generate ignition files |
| **storage-account-v2** | Setup storage infrastructure | Create storage accounts, setup containers, upload bootstrap files |
| **managed-identity** | Setup Azure integration | Create managed identity, assign roles, setup disk encryption |
| **control-plane** | Deploy masters and bootstrap | Deploy LBs, DNS, image, bootstrap VM, 3 master VMs |
| **workers** | Deploy workers and scale | Deploy 1 worker VM, apply machinesets, configure storage, wait for completion |

---

## Environment Variable Mapping

```yaml
POC Config Variables → Azure Resources

cluster_name: adha-hgw-lab-poc
    ↓
base_resource_name: adha-hgw-lab-poc
    ↓
Azure resources named: *-adha-hgw-lab-poc-*
(e.g., vm-adha-hgw-lab-poc-1-ocp-master-0)

master_replicas: 3
    ↓
3 Master VM ARM deployments
    ↓
3 master nodes in cluster

worker_replicas: 1
    ↓
1 Worker machine in initial machineset
    ↓
1 worker node joins cluster
(2 infra nodes created automatically)

master_compute_type: Standard_D8s_v3
    ↓
Each master VM SKU: 8 vCPU, 32GB RAM

subnet IDs and resource group
    ↓
VMs placed in correct VNets and subnets

storage_sa: adhapocstraccnt01
    ↓
Storage account for bootstrap and general use

keyvault_name: kvadhahgwpoc01
    ↓
Key Vault with:
    • pull secret (for downloading OCP images)
    • kubeconfig (for post-install config)
    • CMK keys (for disk encryption)
```

---

## Networking Overview

```
Internet
   ↓
Azure Load Balancer (Public IP if configured)
   ↓
┌─────────────────────────────────────────────────┐
│ POC Virtual Network (10.16.0.0/16)              │
├─────────────────────────────────────────────────┤
│                                                 │
│ Master Subnet (10.16.0.0/24)                   │
│ ┌───────────────────────────────────────────┐  │
│ │ Master-0        10.16.0.10                │  │
│ │ Master-1        10.16.0.11                │  │
│ │ Master-2        10.16.0.12                │  │
│ │ Internal LB     10.16.0.5 (API)           │  │
│ │ Internal LB     10.16.0.6 (Apps)          │  │
│ └───────────────────────────────────────────┘  │
│                                                 │
│ Worker Subnet (10.16.1.0/24)                   │
│ ┌───────────────────────────────────────────┐  │
│ │ Worker-0        10.16.1.10                │  │
│ │ Infra-0         10.16.1.11                │  │
│ │ Infra-1         10.16.1.12                │  │
│ └───────────────────────────────────────────┘  │
│                                                 │
│ Private DNS Zone: adha-hgw-lab-poc.delhealthlab.com
│ ┌───────────────────────────────────────────┐  │
│ │ api.adha-hgw-lab-poc.delhealthlab.com     │  │
│ │   → 10.16.0.5 (Internal LB)               │  │
│ │                                           │  │
│ │ *.apps.adha-hgw-lab-poc.delhealthlab.com  │  │
│ │   → 10.16.0.6 (Internal LB)               │  │
│ └───────────────────────────────────────────┘  │
│                                                 │
└─────────────────────────────────────────────────┘
   ↓
Service Network: 172.60.0.0/16 (Internal to OCP)
   ↓
Pod Network: 12.126.0.0/14 (Internal to OCP)
```

---

## Deployment Timeline

```
Phase                    Duration    Total
─────────────────────────────────────────────────
Role: initialise         40-50 min   0:40 - 0:50
Role: storage-account    20-30 min   1:00 - 1:20
Role: managed-identity   10-15 min   1:10 - 1:35
Role: control-plane      60-80 min   2:10 - 2:55
  ├─ LB creation         5 min
  ├─ DNS setup           5 min
  ├─ Image creation      10 min
  ├─ Bootstrap VM        15-20 min
  ├─ Masters boot        30-40 min
  └─ Bootstrap cleanup   5 min
Role: workers           30-40 min   2:40 - 3:35
  ├─ Worker VM creation  10 min
  ├─ Infra nodes         10 min
  ├─ Storage config      5 min
  └─ Wait for ready      10-20 min
─────────────────────────────────────────────────
Total Expected Time      180-220 min (3-3.5 hours)
```

---

## Post-Deployment Cluster State

After successful deployment:

```
Nodes (6):
├─ master-0 (Ready, master role)
├─ master-1 (Ready, master role)
├─ master-2 (Ready, master role)
├─ worker-0 (Ready, worker role)
├─ infra-0  (Ready, infra role)
└─ infra-1  (Ready, infra role)

Services:
├─ Kubernetes API: https://api.adha-hgw-lab-poc.delhealthlab.com:6443
├─ OpenShift Console: https://console-openshift-console.apps.adha-hgw-lab-poc.delhealthlab.com
└─ OAuth Server: https://oauth-openshift.apps.adha-hgw-lab-poc.delhealthlab.com

Storage:
├─ Image Registry: Configured on Azure storage account
├─ Storage classes: Available for PVC creation
└─ Persistent volumes: Can be created

Cluster Features:
├─ etcd: 3-node cluster (high availability)
├─ API Server: 3 instances (high availability)
├─ kubelet: Running on all nodes
├─ kube-proxy: Running on all nodes
├─ container runtime: cri-o (Red Hat preferred)
└─ CNI: OpenShift SDN or OVN-Kubernetes

Operators Status: All "Available" ✅
├─ apiserver-operator
├─ authentication
├─ cloud-credential-operator
├─ cluster-autoscaler-operator
├─ console-operator
├─ controller-manager-operator
├─ csi-snapshot-controller-operator
├─ dns-operator
├─ etcd-operator
├─ image-registry-operator
├─ ingress-operator
├─ insights-operator
├─ kube-apiserver-operator
├─ kube-controller-manager-operator
├─ kube-scheduler-operator
├─ kubelet-serving-ca-injector
├─ machine-api-operator
├─ machine-approver
├─ machine-config-operator
├─ marketplace-operator
├─ monitoring-operator
├─ network-operator
├─ node-tuning-operator
├─ openshift-apiserver-operator
├─ openshift-controller-manager-operator
├─ openshift-samples-operator
├─ operator-lifecycle-manager
├─ operator-lifecycle-manager-catalog
├─ operator-lifecycle-manager-packageserver
├─ service-ca-operator
├─ storage-operator
└─ and more...
```

---

This architecture ensures:
- **High Availability**: 3 master nodes with etcd cluster
- **Scalability**: Worker replicas can be adjusted post-deployment
- **Azure Integration**: Native Azure storage, identity, and compute integration
- **Security**: Disk encryption, managed identities, private DNS
- **Resilience**: Load balancers, health checks, automatic failover
