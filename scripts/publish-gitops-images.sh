#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
ARTIFACT_DIR="${1:-$REPO_DIR/container-artifact}"
: "${SOURCE_SHA:?SOURCE_SHA szükséges}"
: "${RUN_ID:?RUN_ID szükséges}"
: "${RUN_ATTEMPT:?RUN_ATTEMPT szükséges}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY szükséges}"
: "${GITHUB_ACTOR:?GITHUB_ACTOR szükséges}"
: "${GHCR_TOKEN:?GHCR_TOKEN szükséges}"
: "${GITHUB_OUTPUT:?GITHUB_OUTPUT szükséges}"

if [[ ! "$SOURCE_SHA" =~ ^[0-9a-f]{40}$ ]]; then
  echo "Hiba: érvénytelen forrás commit SHA." >&2
  exit 2
fi

REPOSITORY_SLUG="${GITHUB_REPOSITORY,,}"
if [[ ! "$REPOSITORY_SLUG" =~ ^[a-z0-9_.-]+/[a-z0-9_.-]+$ ]]; then
  echo "Hiba: érvénytelen GitHub repository: $GITHUB_REPOSITORY" >&2
  exit 2
fi

TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/gitops-image-publish.XXXXXX")"
DOCKER_LOGGED_IN=0
cleanup() {
  if [[ "$DOCKER_LOGGED_IN" -eq 1 ]]; then
    docker logout ghcr.io >/dev/null 2>&1 || true
  fi
  rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

if ! (cd "$ARTIFACT_DIR" && sha256sum --check converter-images.tar.gz.sha256); then
  echo "Hiba: a konténer artifact ellenőrzőösszege hibás vagy hiányzik." >&2
  exit 1
fi

if ! gzip -dc "$ARTIFACT_DIR/converter-images.tar.gz" | docker load; then
  echo "Hiba: a CI által átvizsgált image artifact betöltése nem sikerült." >&2
  exit 1
fi

python3 - "$ARTIFACT_DIR/container-image-manifest.json" \
  "$SOURCE_SHA" "$RUN_ID" "$RUN_ATTEMPT" "$GITHUB_REPOSITORY" <<'PY'
import json
import re
import subprocess
import sys
from pathlib import Path

manifest_path, source_sha, run_id, run_attempt, repository = sys.argv[1:]
manifest = json.loads(Path(manifest_path).read_text(encoding="utf-8"))
expected = {
    "source_sha": source_sha,
    "run_id": run_id,
    "run_attempt": run_attempt,
    "repository": repository,
}
for key, value in expected.items():
    if manifest.get(key) != value:
        raise SystemExit(f"Az image manifest eltérő {key} értéket tartalmaz.")

images = manifest.get("images")
if not isinstance(images, dict) or set(images) != {"backend", "frontend"}:
    raise SystemExit("Az image manifest nem tartalmazza a várt backend és frontend image-et.")

for name, image in images.items():
    reference = f"converter-{name}:{source_sha}"
    if image.get("reference") != reference:
        raise SystemExit(f"Váratlan {name} image-hivatkozás: {image.get('reference')}")
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", str(image.get("image_id", ""))):
        raise SystemExit(f"Érvénytelen image ID a manifestben: {name}")
    actual_id = subprocess.check_output(
        ["docker", "image", "inspect", "--format", "{{.Id}}", reference],
        text=True,
    ).strip()
    if actual_id != image["image_id"]:
        raise SystemExit(f"A betöltött image nem egyezik a CI-manifesttel: {name}")
PY

printf '%s' "$GHCR_TOKEN" | docker login ghcr.io \
  --username "$GITHUB_ACTOR" --password-stdin
DOCKER_LOGGED_IN=1

publish_image() {
  local name="$1"
  local local_reference="converter-$name:$SOURCE_SHA"
  local remote_repository="ghcr.io/$REPOSITORY_SLUG/$name"
  local remote_reference="$remote_repository:sha-$SOURCE_SHA"
  local expected_image_id existing_image_id digest push_log

  expected_image_id="$(docker image inspect --format '{{.Id}}' "$local_reference")"
  if docker pull "$remote_reference" >"$TEMP_DIR/$name-pull.log" 2>&1; then
    existing_image_id="$(docker image inspect --format '{{.Id}}' "$remote_reference")"
    if [[ "$existing_image_id" != "$expected_image_id" ]]; then
      echo "Hiba: a rögzített image tag már más tartalmat jelöl: $remote_reference" >&2
      return 1
    fi
    digest="$(docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' \
      "$remote_reference" | awk -F@ -v repository="$remote_repository" \
        '$1 == repository { print $2; exit }')"
  else
    docker tag "$local_reference" "$remote_reference"
    push_log="$TEMP_DIR/$name-push.log"
    docker push "$remote_reference" 2>&1 | tee "$push_log" >&2
    digest="$(sed -nE \
      's/.*digest: (sha256:[0-9a-f]{64})([[:space:]].*)?/\1/p' "$push_log" | tail -n 1)"
  fi

  if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "Hiba: nem sikerült lekérni az image digestet: $remote_reference" >&2
    return 1
  fi
  printf '%s\n' "$digest"
}

BACKEND_DIGEST="$(publish_image backend)"
FRONTEND_DIGEST="$(publish_image frontend)"
IMAGE_ROOT="ghcr.io/$REPOSITORY_SLUG"
{
  printf 'image_root=%s\n' "$IMAGE_ROOT"
  printf 'backend_digest=%s\n' "$BACKEND_DIGEST"
  printf 'frontend_digest=%s\n' "$FRONTEND_DIGEST"
} >> "$GITHUB_OUTPUT"

printf 'Közzétéve és ellenőrizve: %s/backend@%s\n' "$IMAGE_ROOT" "$BACKEND_DIGEST"
printf 'Közzétéve és ellenőrizve: %s/frontend@%s\n' "$IMAGE_ROOT" "$FRONTEND_DIGEST"
