#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY szükséges}"
: "${GITHUB_REPOSITORY_OWNER:?GITHUB_REPOSITORY_OWNER szükséges}"
: "${SOURCE_SHA:?SOURCE_SHA szükséges}"
: "${GH_TOKEN:?GH_TOKEN szükséges}"
: "${IMAGE_ROOT:?IMAGE_ROOT szükséges}"
: "${BACKEND_DIGEST:?BACKEND_DIGEST szükséges}"
: "${FRONTEND_DIGEST:?FRONTEND_DIGEST szükséges}"

if [[ ! "$SOURCE_SHA" =~ ^[0-9a-f]{40}$ ]]; then
  echo "Hiba: érvénytelen forrás commit SHA." >&2
  exit 2
fi

git -C "$REPO_DIR" fetch --quiet origin main
MAIN_SHA="$(git -C "$REPO_DIR" rev-parse origin/main)"
if [[ "$MAIN_SHA" != "$SOURCE_SHA" ]]; then
  printf 'Elavult CI futás; a main már %s commiton áll, ezért nem készül promotion PR.\n' \
    "$MAIN_SHA"
  exit 0
fi

BRANCH="gitops/development-image-promotion"
VALUES_FILE="deploy/helm/converter/values-gitops-development.yaml"
git -C "$REPO_DIR" switch --force-create "$BRANCH" origin/main
python3 "$SCRIPT_DIR/update-gitops-values.py" set development \
  "$IMAGE_ROOT" "$SOURCE_SHA" "$BACKEND_DIGEST" "$FRONTEND_DIGEST"
git -C "$REPO_DIR" add "$VALUES_FILE"

if git -C "$REPO_DIR" diff --cached --quiet; then
  echo "A development környezet már ezt az image digestet használja."
  exit 0
fi

SHORT_SHA="${SOURCE_SHA:0:12}"
PR_TITLE="chore(gitops): promote $SHORT_SHA to development"
git -C "$REPO_DIR" config user.name "github-actions[bot]"
git -C "$REPO_DIR" config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git -C "$REPO_DIR" commit -m "$PR_TITLE"
git -C "$REPO_DIR" push --force origin "HEAD:refs/heads/$BRANCH"

BODY_FILE="$(mktemp "${TMPDIR:-/tmp}/gitops-promotion-pr.XXXXXX")"
trap 'rm -f "$BODY_FILE"' EXIT
cat > "$BODY_FILE" <<EOF
## Development image promotion

This PR selects the images built and scanned from commit `$SOURCE_SHA`.

- Backend: `$IMAGE_ROOT/backend@$BACKEND_DIGEST`
- Frontend: `$IMAGE_ROOT/frontend@$FRONTEND_DIGEST`

After merge, the Argo CD development Application reconciles the Helm chart from `main`.
The container images are pinned by digest; staging promotion can reuse these same digests.
EOF

EXISTING_PR="$(gh pr list --state open --base main --head "$GITHUB_REPOSITORY_OWNER:$BRANCH" \
  --json number --jq '.[0].number // empty')"
if [[ -n "$EXISTING_PR" ]]; then
  gh pr edit "$EXISTING_PR" --title "$PR_TITLE" --body-file "$BODY_FILE"
  printf 'A fejlesztői promotion PR frissítve: #%s\n' "$EXISTING_PR"
else
  gh pr create --base main --head "$BRANCH" \
    --title "$PR_TITLE" --body-file "$BODY_FILE"
fi
