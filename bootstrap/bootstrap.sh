#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="openshift-gitops"
DEPLOY_SCOPE="all"

usage() {
  echo "Usage: $0 [--gitops-only | --rhacm-only | --policies-only | --all]"
  exit 1
}

# Parse arguments
while [[ $# -gt 0 ]]; do
  case "$1" in
    --gitops-only) DEPLOY_SCOPE="gitops"; shift ;;
    --rhacm-only) DEPLOY_SCOPE="rhacm"; shift ;;
    --policies-only) DEPLOY_SCOPE="policies"; shift ;;
    --all) DEPLOY_SCOPE="all"; shift ;;
    *) usage ;;
  esac
done

echo "🚀 Starting bootstrap with scope: $DEPLOY_SCOPE"

#############################################
# 1. Install GitOps Operator (always needed)
#############################################
echo "👉 Applying GitOps Operator Subscription..."
oc apply -f bootstrap/00-gitops-subscription.yaml

echo "⏳ Waiting for GitOps Operator CSV to reach 'Succeeded'..."
while true; do
  PHASE=$(oc get csv -n openshift-operators -o jsonpath='{.items[?(@.metadata.name contains "gitops")].status.phase}' || true)
  echo "   Current status: $PHASE"
  if [[ "$PHASE" == "Succeeded" ]]; then
    break
  fi
  sleep 10
done
echo "✅ GitOps Operator installed successfully!"

#############################################
# 2. Deploy ArgoCD Instance
#############################################
echo "👉 Applying ArgoCD Instance..."
oc apply -f bootstrap/01-argocd-instance.yaml

echo "⏳ Waiting for ArgoCD pods to be ready..."
oc rollout status deploy/openshift-gitops-server -n $NAMESPACE --timeout=300s
oc rollout status deploy/openshift-gitops-repo-server -n $NAMESPACE --timeout=300s
oc rollout status deploy/openshift-gitops-applicationset-controller -n $NAMESPACE --timeout=300s
echo "✅ ArgoCD is ready!"

#############################################
# 3. GitLab Credentials (optional)
#############################################
if [[ -f bootstrap/gitops-creds.yaml ]]; then
  echo "👉 Creating credentials secret..."
  oc apply -f bootstrap/gitops-creds.yaml
fi

#############################################
# 4. Apply Root ApplicationSet
#############################################
case "$DEPLOY_SCOPE" in
  gitops)
    echo "👉 Deploying GitOps only..."
    oc apply -f bootstrap/02-root-applicationset.yaml
    echo "⚠️ Make sure 'deployGitOps: true' and others false in overlays/*/values.yaml"
    ;;
  rhacm)
    echo "👉 Deploying RHACM only..."
    oc apply -f bootstrap/02-root-applicationset.yaml
    echo "⚠️ Make sure 'deployRHACM: true' and others false in overlays/*/values.yaml"
    ;;
  policies)
    echo "👉 Deploying Policies only..."
    oc apply -f bootstrap/02-root-applicationset.yaml
    echo "⚠️ Make sure 'deployPolicies: true' and others false in overlays/*/values.yaml"
    ;;
  all)
    echo "👉 Deploying all components (GitOps, RHACM, Policies, Cert-Manager)..."
    oc apply -f bootstrap/02-root-applicationset.yaml
    ;;
esac

echo "✅ Bootstrap completed! ArgoCD is now syncing according to $DEPLOY_SCOPE mode."
