#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
CHART_DIR="$REPO_DIR/deploy/helm/converter"
TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/converter-helm-check.XXXXXX")"
trap 'rm -rf "$TEMP_DIR"' EXIT

command -v helm >/dev/null 2>&1 || {
  echo "Hiba: a Helm parancs nem található." >&2
  exit 1
}

for environment in development staging; do
  helm lint "$CHART_DIR" \
    --values "$CHART_DIR/values-$environment.yaml"
  helm lint "$CHART_DIR" \
    --values "$CHART_DIR/values-$environment.yaml" \
    --values "$CHART_DIR/values-gitops-$environment.yaml"

  helm template converter "$CHART_DIR" \
    --namespace "converter-$environment" \
    --values "$CHART_DIR/values-$environment.yaml" \
    > "$TEMP_DIR/$environment-manual.yaml"

  helm template converter-gitops "$CHART_DIR" \
    --namespace "converter-gitops-$environment" \
    --values "$CHART_DIR/values-$environment.yaml" \
    --values "$CHART_DIR/values-gitops-$environment.yaml" \
    --set-string image.backend.digest=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
    --set-string image.frontend.digest=sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb \
    > "$TEMP_DIR/$environment-gitops.yaml"

  grep -Fq "ghcr.io/urbanxd/devops-beadando/backend@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" \
    "$TEMP_DIR/$environment-gitops.yaml"
  grep -Fq "ghcr.io/urbanxd/devops-beadando/frontend@sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" \
    "$TEMP_DIR/$environment-gitops.yaml"
done

echo "A Helm chart lint és a négy környezeti renderelés sikeres."
