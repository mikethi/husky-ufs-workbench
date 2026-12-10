#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

ROOT="${HUSKY_UFS_ROOT:-$HOME/husky-ufs-online-20261210T081133Z}"
EVIDENCE="$ROOT/evidence"
STAGE="$HOME/husky-ufs-workbench-publication"
FULL="mikethi/husky-ufs-workbench"
BRANCH="workbench/initial-public-release"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
LOG="$HOME/continue-husky-ufs-publication-$STAMP.txt"

exec > >(tee "$LOG") 2>&1

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "=== RESUME PUBLICATION PREPARATION ==="
echo "Repository: $FULL"
echo "Staging: $STAGE"
echo "Branch: $BRANCH"
echo "No commit or push."

[[ -d "$STAGE/.git" ]] || fail "Existing clone not found."
[[ -d "$EVIDENCE" ]] || fail "Evidence directory missing."

ORIGIN="$(git -C "$STAGE" remote get-url origin)"
[[ "$ORIGIN" == "https://github.com/$FULL.git" ]] ||
    fail "Unexpected clone origin: $ORIGIN"

PRIVATE="$(gh repo view "$FULL" --json isPrivate --jq '.isPrivate')"
[[ "$PRIVATE" == false ]] || fail "Repository is not public."

echo
echo "=== VERIFY EMPTY CLONE ==="
if git -C "$STAGE" rev-parse --verify HEAD >/dev/null 2>&1; then
    fail "Clone now has a commit; inspect it before continuing."
fi

if find "$STAGE" -mindepth 1 -maxdepth 1 ! -name .git -print -quit |
    grep -q .; then
    fail "Unexpected files already exist in staging clone."
fi

echo "Confirmed: repository has no commits and no working files."

echo
echo "=== CREATE UNBORN PUBLICATION BRANCH ==="
if git -C "$STAGE" show-ref --verify --quiet "refs/heads/$BRANCH"; then
    fail "Publication branch already exists."
fi

git -C "$STAGE" symbolic-ref HEAD "refs/heads/$BRANCH"
[[ "$(git -C "$STAGE" branch --show-current)" == "$BRANCH" ]] ||
    fail "Could not establish publication branch."

echo
echo "=== VERIFY REQUIRED SCRIPTS ==="
REQUIRED=(
  menu.sh
  resume-husky-ufs-online-build.sh
  resume-husky-ufs-online-build-v1.sh
  resume-husky-ufs-integration-v2.sh
  resume-husky-ufs-integration-v3.sh
)

for name in "${REQUIRED[@]}"; do
    [[ -f "$HOME/$name" ]] || fail "Missing $name"
    bash -n "$HOME/$name" || fail "Syntax error in $name"
done

CURRENT_HASH="$(sha256sum "$HOME/resume-husky-ufs-online-build.sh" | awk '{print $1}')"
V1_HASH="$(sha256sum "$HOME/resume-husky-ufs-online-build-v1.sh" | awk '{print $1}')"
[[ "$CURRENT_HASH" == "$V1_HASH" ]] ||
    fail "Current and V1 build scripts differ."

echo "Current and V1 intentionally identical: $CURRENT_HASH"

echo
echo "=== COPY WORKBENCH SCRIPTS ==="
SCRIPTS=(
  menu.sh
  resume-husky-ufs-online-build.sh
  resume-husky-ufs-online-build-v1.sh
  resume-husky-ufs-integration-v2.sh
  resume-husky-ufs-integration-v3.sh
  patch-resume-husky-ufs-build-deps.sh
  migrate-husky-ufs-to-shared-menu.sh
  fix-husky-ufs-v3-menu.sh
  fix-husky-ufs-v3-menu-v2.sh
  install-resume-husky-ufs-v3.sh
  inspect-husky-ufs-uboot-commit.sh
  audit-husky-ufs-commit-payload.sh
  audit-husky-ufs-script-paths.sh
  install-husky-ufs-workbench-into-uboot.sh
  create-husky-ufs-workbench-repo.sh
  prepare-husky-ufs-publication.sh
  continue-husky-ufs-publication.sh
)

for name in "${SCRIPTS[@]}"; do
    if [[ -f "$HOME/$name" ]]; then
        install -m 755 "$HOME/$name" "$STAGE/$name"
        echo "COPIED $name"
    else
        echo "OPTIONAL SCRIPT ABSENT: $name"
    fi
done

echo
echo "=== COPY ALL WORKBENCH REPORTS AND EVIDENCE ==="
mkdir -p "$STAGE/evidence"
cp -a "$EVIDENCE/." "$STAGE/evidence/"

echo
echo "=== WRITE README ==="
cat > "$STAGE/README.md" <<'EOF'
# Husky UFS Workbench

Research and integration workbench for UFS bring-up on Google Pixel 8 Pro
(Husky / Tensor G3 / Zuma).

## Main scripts

- `menu.sh` — shared interactive workbench menu.
- `resume-husky-ufs-online-build.sh` — current sandbox build workflow.
- `resume-husky-ufs-online-build-v1.sh` — preserved V1 snapshot.
- `resume-husky-ufs-integration-v2.sh` — integration audit actions.
- `resume-husky-ufs-integration-v3.sh` — UFS test discovery and validation.

The current build script and V1 are intentionally identical snapshots.

## External source repositories

The workbench audits these repositories; their source trees are not copied here.

- https://github.com/u-boot/u-boot
- https://github.com/mikethi/pmos-husky
- https://github.com/mikethi/linux-omamobile
- https://github.com/derekross/omamobile
- https://github.com/Trijal08/pixel-boot-control

## Hardware status

A successful sandbox build does not establish physical Husky UFS operation.
GS301 host-controller integration, read-only device discovery and physical
boot validation must be assessed independently.

No physical device write or flash operation is authorized by this workbench.
EOF

echo
echo "=== PERMISSIONS AND SYNTAX ==="
find "$STAGE" -maxdepth 1 -type f -name '*.sh' -exec chmod 755 {} +

while IFS= read -r -d '' f; do
    bash -n "$f" || fail "Syntax error: $f"
    echo "SYNTAX_OK ${f##*/}"
done < <(find "$STAGE" -maxdepth 1 -type f -name '*.sh' -print0)

echo
echo "=== CREDENTIAL MARKER SCAN ==="
PATTERN='(-----BEGIN ([A-Z ]+ )?PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16})'
FOUND=0

while IFS= read -r -d '' f; do
    if grep -IEni "$PATTERN" "$f" >/dev/null 2>&1; then
        COUNT="$(grep -IEni "$PATTERN" "$f" 2>/dev/null | wc -l)"
        echo "REVIEW_REQUIRED $f ($COUNT lines; values suppressed)"
        FOUND=$((FOUND + 1))
    fi
done < <(find "$STAGE" -type f -print0)

echo "Files with credential-marker matches: $FOUND"

echo
echo "=== PATH REVIEW INVENTORY ==="
{
    grep -RInE \
      '/home/[A-Za-z0-9_.-]+/|\$HOME/|/mnt/[a-z]/|/tmp/' \
      "$STAGE" --include='*.sh' --include='*.md' --include='*.txt' || true
} > "$STAGE/PATH-REVIEW.txt"

echo "Path reference report created."
echo "Review it before publication."

echo
echo "=== HASH MANIFEST ==="
(
    cd "$STAGE"
    find . -type f ! -name SHA256SUMS -print0 |
      sort -z |
      xargs -0 -r sha256sum > SHA256SUMS
)

echo
echo "=== FILE INVENTORY ==="
find "$STAGE" -type f -printf '%s\t%P\n' | sort -n
du -sh "$STAGE"

echo
echo "=== GIT STATUS ==="
git -C "$STAGE" status --short --branch
git -C "$STAGE" diff --stat

echo
echo "=== PREPARATION COMPLETE ==="
echo "Staging: $STAGE"
echo "Branch: $BRANCH"
echo "Credential marker matches: $FOUND"
echo "Log: $LOG"
echo "No commit created."
echo "Nothing pushed."
