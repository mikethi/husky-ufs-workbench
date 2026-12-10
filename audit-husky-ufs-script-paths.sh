#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

ROOT="${HUSKY_UFS_ROOT:-$HOME/husky-ufs-online-20261210T081133Z}"
UBOOT="$ROOT/sources/uboot"
EVIDENCE="$ROOT/evidence"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT="$EVIDENCE/script-path-audit-$STAMP.txt"

mkdir -p "$EVIDENCE"
exec > >(tee "$REPORT") 2>&1

SCRIPTS=(
  "$HOME/menu.sh"
  "$HOME/resume-husky-ufs-online-build.sh"
  "$HOME/resume-husky-ufs-online-build-v1.sh"
  "$HOME/resume-husky-ufs-integration-v2.sh"
  "$HOME/resume-husky-ufs-integration-v3.sh"
  "$HOME/patch-resume-husky-ufs-build-deps.sh"
  "$HOME/migrate-husky-ufs-to-shared-menu.sh"
)

echo "=== READ-ONLY SCRIPT PATH AUDIT ==="
echo "Workspace: $ROOT"
echo "Repository: $UBOOT"
echo "Proposed installation: tools/husky-ufs-workbench/"
echo "No files modified; no staging, branch, commit or push."

for f in "${SCRIPTS[@]}"; do
  echo
  echo "=================================================="
  echo "SCRIPT: $f"
  echo "=================================================="

  if [[ ! -f "$f" ]]; then
    echo "NOT PRESENT"
    continue
  fi

  sha256sum "$f"
  stat -c 'mode=%a size=%s bytes' "$f"
  bash -n "$f" && echo "SYNTAX_OK"

  echo "--- Path-related assignments and defaults ---"
  grep -nE \
    '(^|[[:space:]])(ROOT|WORKSPACE|UBOOT|OUT|BUILD|EVIDENCE|REPORTS|LOGDIR|V[123]|ORIGINAL|SCRIPT_DIR|SELF_DIR|HERE|BASE_DIR|REPO_DIR)=|HUSKY_UFS_ROOT|BASH_SOURCE|readlink|realpath' \
    "$f" || true

  echo "--- Absolute paths and home references ---"
  grep -nE \
    '(/home/|/mnt/|/tmp/|/usr/local/|\$HOME|~/|/workspace/)' \
    "$f" || true

  echo "--- Script-to-script calls and sourcing ---"
  grep -nE \
    '(^|[;&|[:space:]])(source|\.)[[:space:]]|bash[[:space:]]+|exec[[:space:]]+.*\.sh|menu\.sh|integration-v[0-9]+\.sh|online-build' \
    "$f" || true

  echo "--- Working-directory assumptions ---"
  grep -nE \
    '(^|[;&|[:space:]])cd[[:space:]]|pwd|find[[:space:]].*(-name|-path)|git[[:space:]]+-C' \
    "$f" || true

  echo "--- Relative output and input references ---"
  grep -nE \
    '(^|[[:space:]])(\./|\.\./)|tee[[:space:]]|-[[:space:]]*O[[:space:]]|--output|--outdir|REPORT=|LOG=' \
    "$f" || true
done

echo
echo "=================================================="
echo "MENU CALL GRAPH"
echo "=================================================="
if [[ -f "$HOME/menu.sh" ]]; then
  nl -ba "$HOME/menu.sh" | sed -n '1,180p'
fi

echo
echo "=================================================="
echo "V2 INITIALIZATION AND LIBRARY END"
echo "=================================================="
if [[ -f "$HOME/resume-husky-ufs-integration-v2.sh" ]]; then
  nl -ba "$HOME/resume-husky-ufs-integration-v2.sh" |
    sed -n '1,110p;240,310p'
fi

echo
echo "=================================================="
echo "V3 INITIALIZATION AND OUTPUT"
echo "=================================================="
if [[ -f "$HOME/resume-husky-ufs-integration-v3.sh" ]]; then
  nl -ba "$HOME/resume-husky-ufs-integration-v3.sh" |
    sed -n '1,100p;210,290p'
fi

echo
echo "=================================================="
echo "WORKSPACE REPOSITORY PATHS"
echo "=================================================="
for d in \
  "$ROOT/sources/uboot" \
  "$ROOT/sources/pmos-husky" \
  "$ROOT/sources/linux-omamobile" \
  "$ROOT/sources/omamobile" \
  "$ROOT/sources/pixel-boot-control"; do
  if [[ -d "$d/.git" ]]; then
    printf 'FOUND\t%s\t' "$d"
    git -C "$d" rev-parse --short HEAD
  else
    printf 'MISSING\t%s\n' "$d"
  fi
done

echo
echo "=== AUDIT COMPLETE ==="
echo "Report: $REPORT"
echo "No scripts or repository files were changed."
