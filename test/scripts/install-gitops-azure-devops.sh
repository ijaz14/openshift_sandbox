#!/usr/bin/env bash
set -euo pipefail

subscription_id="${AZURE_SUBSCRIPTION_ID:-}"
tenant_id="${AZURE_TENANT_ID:-${tenantId:-}}"
service_principal_id="${servicePrincipalId:-${AZURE_CLIENT_ID:-}}"
service_principal_key="${servicePrincipalKey:-${AZURE_CLIENT_SECRET:-}}"
resource_group="${OCP_RESOURCE_GROUP:-openshift-cluster-lab-54mld-rg}"
keyvault_name="${KEYVAULT_NAME:-kvadhahgwlabdc101cmk}"
cluster_api="${CLUSTER_API:-api.${PRIVATE_DNS:-adha-hgw-lab-dc1.delhealthlab.com}}"

if [[ -z "$subscription_id" || -z "$tenant_id" || -z "$service_principal_id" || -z "$service_principal_key" ]]; then
  echo "Missing required Azure environment variables" >&2
  exit 1
fi

az login --service-principal --username "$service_principal_id" --password "$service_principal_key" --tenant "$tenant_id" >/dev/null
az account set --subscription "$subscription_id"

if ! command -v oc >/dev/null 2>&1; then
  echo "oc CLI is required" >&2
  exit 1
fi

if [[ -f "$HOME/.kube/kubeconfig" ]]; then
  export KUBECONFIG="$HOME/.kube/kubeconfig"
else
  kubeconfig_b64="$(az keyvault secret show --name pipeline-openshift-kubeconfig --vault-name "$keyvault_name" --query value -o tsv)"
  mkdir -p "$HOME/.kube"
  printf '%s' "$kubeconfig_b64" | base64 -d > "$HOME/.kube/config"
  cp "$HOME/.kube/config" "$HOME/.kube/kubeconfig"
  export KUBECONFIG="$HOME/.kube/kubeconfig"
fi

cat <<'EOF' | oc apply -f -
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: openshift-gitops-operator
  namespace: openshift-operators
spec:
  channel: stable
  installPlanApproval: Manual
  name: openshift-gitops-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF

sleep 120

cat <<'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-gitops
  labels:
    openshift.io/cluster-monitoring: 'true'
EOF

cat <<'EOF' | oc apply -f -
apiVersion: argoproj.io/v1alpha1
kind: ArgoCD
metadata:
  name: openshift-gitops
  namespace: openshift-gitops
spec:
  server:
    route:
      enabled: true
      tls:
        insecureEdgeTerminationPolicy: Redirect
        termination: edge
  dex:
    openShiftOAuth: true
EOF

sleep 120

cat <<'EOF' | oc apply -f -
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: platform
  namespace: openshift-gitops
spec:
  destinations:
    - namespace: '*'
      server: 'https://kubernetes.default.svc'
  sourceRepos:
    - '*'
EOF

cat <<'EOF' | oc apply -f -
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: integration
  namespace: openshift-gitops
spec:
  destinations:
    - namespace: '*'
      server: 'https://kubernetes.default.svc'
  sourceRepos:
    - '*'
EOF

echo "OpenShift GitOps installation complete"
