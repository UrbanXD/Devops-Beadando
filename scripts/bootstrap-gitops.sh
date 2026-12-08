#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
ARGOCD_VERSION="v3.6.4"
KIND_CLUSTER="${KIND_CLUSTER:-converter}"
KUBE_CONTEXT_OVERRIDE="${KUBE_CONTEXT:-}"

usage() {
  echo "Használat: $0 <development|staging> [kind-klaszter]" >&2
  exit 2
}

[[ $# -ge 1 && $# -le 2 ]] || usage
ENVIRONMENT="$1"
case "$ENVIRONMENT" in
  development)
    NAMESPACE="converter-gitops-dev"
    APPLICATION="converter-gitops-development"
    ;;
  staging)
    NAMESPACE="converter-gitops-staging"
    APPLICATION="converter-gitops-staging"
    ;;
  *) usage ;;
esac

if [[ $# -eq 2 ]]; then
  KIND_CLUSTER="$2"
fi
KUBE_CONTEXT="${KUBE_CONTEXT_OVERRIDE:-kind-$KIND_CLUSTER}"
export KIND_CLUSTER KUBE_CONTEXT

for command_name in kind kubectl python3; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "Hiba: a(z) $command_name parancs nem található." >&2
    exit 1
  }
done

python3 "$SCRIPT_DIR/update-gitops-values.py" check "$ENVIRONMENT"
bash "$SCRIPT_DIR/deploy-k8s.sh" cluster "$KIND_CLUSTER"
bash "$SCRIPT_DIR/deploy-k8s.sh" prepare "$ENVIRONMENT" "$KIND_CLUSTER" "$NAMESPACE"

kubectl --context "$KUBE_CONTEXT" create namespace argocd \
  --dry-run=client -o yaml \
  | kubectl --context "$KUBE_CONTEXT" apply -f -

if ! kubectl --context "$KUBE_CONTEXT" -n argocd \
  get deployment argocd-server >/dev/null 2>&1; then
  kubectl --context "$KUBE_CONTEXT" apply --server-side --force-conflicts \
    --namespace argocd \
    --filename "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
fi

kubectl --context "$KUBE_CONTEXT" wait --for=condition=Established \
  --timeout=180s crd/applications.argoproj.io
kubectl --context "$KUBE_CONTEXT" -n argocd rollout status \
  deployment/argocd-server --timeout=5m
kubectl --context "$KUBE_CONTEXT" -n argocd rollout status \
  deployment/argocd-repo-server --timeout=5m
kubectl --context "$KUBE_CONTEXT" -n argocd rollout status \
  statefulset/argocd-application-controller --timeout=5m

kubectl --context "$KUBE_CONTEXT" apply \
  --filename "$REPO_DIR/deploy/argocd/applications/$ENVIRONMENT.yaml"

if ! kubectl --context "$KUBE_CONTEXT" -n argocd wait \
  --for='jsonpath={.status.sync.status}=Synced' \
  --timeout=10m "application/$APPLICATION"; then
  echo "Az Argo CD alkalmazás még nem szinkronizált; aktuális állapot:" >&2
  kubectl --context "$KUBE_CONTEXT" -n argocd get "application/$APPLICATION" -o yaml >&2 || true
  kubectl --context "$KUBE_CONTEXT" -n "$NAMESPACE" get pods,events >&2 || true
  exit 1
fi
if ! kubectl --context "$KUBE_CONTEXT" -n argocd wait \
  --for='jsonpath={.status.health.status}=Healthy' \
  --timeout=10m "application/$APPLICATION"; then
  echo "Az Argo CD alkalmazás szinkronizált, de nem Healthy állapotú:" >&2
  kubectl --context "$KUBE_CONTEXT" -n argocd get "application/$APPLICATION" -o yaml >&2 || true
  kubectl --context "$KUBE_CONTEXT" -n "$NAMESPACE" get pods,events >&2 || true
  exit 1
fi

kubectl --context "$KUBE_CONTEXT" -n "$NAMESPACE" get deployments,statefulsets,pods,pvc
printf '\nArgo CD alkalmazás: %s\n' "$APPLICATION"
printf 'Kubernetes context: %s\n' "$KUBE_CONTEXT"
