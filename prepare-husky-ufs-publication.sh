#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

OWNER="mikethi"
REPO="husky-ufs-workbench"
FULL="$OWNER/$REPO"
URL="https://github.com/$FULL.git"

ROOT="${HUSKY_UFS_ROOT:-$HOME/husky-ufs-online-20261210T081133Z}"
EVIDENCE="$ROOT/evidence"
STAGE="$HOME/husky-ufs-workbench-publication"
BRANCH="workbench/initial-public-release"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
LOG="$HOME/prepare-husky-ufs-publication-$STAMP.txt"

exec > >(tee "$LOG") 2>&1

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "=================================================="
echo "PREPARE PUBLICATION STAGING COPY"
echo "=================================================="
echo "GitHub:    $URL"
echo "Workspace: $ROOT"
echo "Staging:   $STAGE"
echo "Branch:    $BRANCH"
echo "No commit or push will occur."

command -v gh >/dev/null || fail "gh CLI missing."
command -v git >/dev/null || fail "git missing."
command -v python3 >/dev/null || fail "python3 missing."

gh auth status
ACCOUNT="$(gh api user --jq '.login')"
[[ "$ACCOUNT" == "$OWNER" ]] || fail "Wrong authenticated GitHub account: $ACCOUNT"

gh repo view "$FULL" --json visibility,isPrivate \
  --jq '"visibility=\(.visibility) private=\(.isPrivate)"'

PRIVATE="$(gh repo view "$FULL" --json isPrivate --jq '.isPrivate')"
[[ "$PRIVATE" == "false" ]] || fail "Repository is not public."

[[ -d "$EVIDENCE" ]] || fail "Evidence directory missing."
[[ ! -e "$STAGE" ]] || fail "Staging directory already exists; refusing overwrite."

echo
echo "=== VERIFY REQUIRED WORKBENCH SCRIPTS ==="
REQUIRED=(
  menu.sh
  resume-husky-ufs-online-build.sh
  resume-husky-ufs-online-build-v1.sh
  resume-husky-ufs-integration-v2.sh
  resume-husky-ufs-integration-v3.sh
)

for name in "${REQUIRED[@]}"; do
    [[ -f "$HOME/$name" ]] || fail "Missing required script: $HOME/$name"
    bash -n "$HOME/$name" || fail "Syntax error: $HOME/$name"
    sha256sum "$HOME/$name"
done

CURRENT_HASH="$(sha256sum "$HOME/resume-husky-ufs-online-build.sh" | awk '{print $1}')"
V1_HASH="$(sha256sum "$HOME/resume-husky-ufs-online-build-v1.sh" | awk '{print $1}')"
[[ "$CURRENT_HASH" == "$V1_HASH" ]] ||
  fail "Current build script and V1 differ; inspect before publication."
echo "Confirmed intentional current/V1 identity: $CURRENT_HASH"

echo
echo "=== CLONE EMPTY PUBLICATION REPOSITORY ==="
git clone "$URL" "$STAGE"
cd "$STAGE"

[[ -z "$(git status --porcelain)" ]] ||
  fail "Fresh clone unexpectedly has local changes."

TRACKED="$(git ls-tree -r --name-only HEAD)"
[[ -z "$TRACKED" ]] ||
  fail "GitHub repository is not empty; refusing to overlay existing content."

git switch --orphan "$BRANCH"

echo
echo "=== COPY WORKBENCH SCRIPTS ==="
for name in \
  menu.sh \
  resume-husky-ufs-online-build.sh \
  resume-husky-ufs-online-build-v1.sh \
  resume-husky-ufs-integration-v2.sh \
  resume-husky-ufs-integration-v3.sh \
  patch-resume-husky-ufs-build-deps.sh \
  migrate-husky-ufs-to-shared-menu.sh \
  inspect-husky-ufs-uboot-commit.sh \
  audit-husky-ufs-commit-payload.sh \
  audit-husky-ufs-script-paths.sh \
  install-husky-ufs-workbench-into-uboot.sh \
  create-husky-ufs-workbench-repo.sh \
  prepare-husky-ufs-publication.sh; do

    if [[ -f "$HOME/$name" ]]; then
        install -m 755 "$HOME/$name" "$STAGE/$name"
        echo "COPIED $name"
    else
        echo "NOT PRESENT (skipped): $name"
    fi
done

echo
echo "=== COPY REPORTS AND EVIDENCE ==="
mkdir -p "$STAGE/evidence"
cp -a "$EVIDENCE/." "$STAGE/evidence/"

echo
echo "=== CREATE REPOSITORY GUIDE ==="
cat > "$STAGE/README.md" <<'EOF'
# Husky UFS Workbench

Public research and integration workbench for UFS bring-up on the
Google Pixel 8 Pro (Husky / Tensor G3 / Zuma).

## Contents

- `menu.sh` — interactive workbench menu.
- `resume-husky-ufs-online-build.sh` — current sandbox build workflow.
- `resume-husky-ufs-online-build-v1.sh` — preserved V1 snapshot.
- `resume-husky-ufs-integration-v2.sh` — integration audit actions.
- `resume-husky-ufs-integration-v3.sh` — UFS test discovery and validation.
- Additional helper scripts, where included.
- `evidence/` — timestamped reports, logs, discovery output and manifests.

The current build script and V1 are intentionally identical snapshots.

## Source repositories

The scripts audit these repositories as external sources:

- https://github.com/u-boot/u-boot
- https://github.com/mikethi/pmos-husky
- https://github.com/mikethi/linux-omamobile
- https://github.com/derekross/omamobile
- https://github.com/Trijal08/pixel-boot-control

Their source trees are not vendored into this repository.

## Important limitations

A successful sandbox build is not proof of physical Husky UFS operation.
GS301 host-controller integration, read-only device discovery and physical
boot validation must be assessed separately.

No physical device write or flash operation is authorized by these scripts.
EOF

echo
echo "=== SET EXECUTABLE PERMISSIONS ==="
find "$STAGE" -maxdepth 1 -type f -name '*.sh' -exec chmod 755 {} +

echo
echo "=== SYNTAX VALIDATION ==="
while IFS= read -r -d '' f; do
    bash -n "$f" || fail "Syntax failure: $f"
    echo "SYNTAX_OK ${f##*/}"
done < <(find "$STAGE" -maxdepth 1 -type f -name '*.sh' -print0)

echo
echo "=== PUBLICATION SENSITIVE-MARKER SCAN ==="
PATTERN='(-----BEGIN ([A-Z ]+ )?PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16})'
MATCH_FILES=0

while IFS= read -r -d '' f; do
    if grep -IEni "$PATTERN" "$f" >/dev/null 2>&1; then
        COUNT="$(grep -IEni "$PATTERN" "$f" 2>/dev/null | wc -l)"
        echo "REVIEW_REQUIRED $f ($COUNT matching lines; values suppressed)"
        MATCH_FILES=$((MATCH_FILES + 1))
    fi
done < <(find "$STAGE" -type f -print0)

echo "Files with credential-marker matches: $MATCH_FILES"

echo
echo "=== LOCAL PATH AND HOME REFERENCE INVENTORY ==="
grep -RInE \
  '/home/[A-Za-z0-9_.-]+/|\$HOME/|/mnt/[a-z]/|/tmp/' \
  "$STAGE" --include='*.sh' --include='*.md' --include='*.txt' \
  | sed -E 's#(gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,})#[REDACTED-MATCH]#g' \
  > "$STAGE/PATH-REVIEW.txt" || true

echo "Path reference report: $STAGE/PATH-REVIEW.txt"

echo
echo "=== FILE INVENTORY AND SIZE ==="
find "$STAGE" -type f -printf '%s\t%P\n' | sort -n
du -sh "$STAGE"

echo
echo "=== CREATE SHA256 MANIFEST ==="
(
    cd "$STAGE"
    find . -type f ! -name SHA256SUMS -print0 |
      sort -z |
      xargs -0 -r sha256sum > SHA256SUMS
)

echo
echo "=== STAGING REPOSITORY STATUS ==="
git status --short --branch
git diff --stat
git diff --cached --stat

echo
echo "=================================================="
echo "PUBLICATION STAGING PREPARED"
echo "=================================================="
echo "Staging directory: $STAGE"
echo "Branch: $BRANCH"
echo "Credential marker matches: $MATCH_FILES"
echo "Log: $LOG"
echo
echo "NOT COMMITTED."
echo "NOT PUSHED."
echo "Do not publish until path and content review is complete."
