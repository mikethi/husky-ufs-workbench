#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

ROOT="${HUSKY_UFS_ROOT:-$(find "$HOME" -maxdepth 1 -type d \
  -name 'husky-ufs-online-*' -print 2>/dev/null | sort | tail -n 1)}"
UBOOT="$ROOT/sources/uboot"
OUT="$ROOT/evidence/precommit-uboot-$(date -u +%Y%m%dT%H%M%SZ).txt"

mkdir -p "$(dirname "$OUT")"
exec > >(tee "$OUT") 2>&1

echo "=== READ-ONLY PRE-COMMIT INSPECTION ==="
echo "Workspace: $ROOT"
echo "U-Boot:    $UBOOT"
echo "No staging, commits, source edits, or pushes."

if [[ ! -d "$UBOOT/.git" ]]; then
    echo "ERROR: U-Boot Git repository not found."
    exit 1
fi

cd "$UBOOT"
echo
echo "=== REPOSITORY IDENTITY ==="
git remote -v
git branch --show-current
git rev-parse HEAD

echo
echo "=== WORKTREE STATUS ==="
git status --short --branch

echo
echo "=== EXISTING CHANGE SUMMARY ==="
git diff --stat
git diff --cached --stat

echo
echo "=== WORKBENCH SCRIPTS ==="
for f in \
  "$HOME/menu.sh" \
  "$HOME/resume-husky-ufs-online-build.sh" \
  "$HOME/resume-husky-ufs-online-build-v1.sh" \
  "$HOME/resume-husky-ufs-integration-v2.sh" \
  "$HOME/resume-husky-ufs-integration-v3.sh"; do
    if [[ -f "$f" ]]; then
        sha256sum "$f"
    else
        echo "MISSING: $f"
    fi
done

echo
echo "=== WORKSPACE REPORTS AND EVIDENCE ==="
if [[ -d "$ROOT/evidence" ]]; then
    find "$ROOT/evidence" -type f -printf '%P\t%s bytes\n' | sort
fi
if [[ -d "$ROOT/build" ]]; then
    find "$ROOT/build" -type f \
      \( -name '*.txt' -o -name '*.log' -o -name '*manifest*' \) \
      -printf '%P\t%s bytes\n' | sort
fi

echo
echo "=== MENU MIGRATION STATE ==="
if [[ -f "$HOME/menu.sh" ]]; then
    grep -nE 'VERSIONED SCRIPTS|INTEGRATION ACTIONS|UFS repository tests|read -r choice' \
      "$HOME/menu.sh" || true
else
    echo "menu.sh has not been created."
fi
grep -nE 'V2 is now a reusable action library|menu\(\)' \
  "$HOME/resume-husky-ufs-integration-v2.sh" || true

echo
echo "=== INSPECTION COMPLETE ==="
echo "Report: $OUT"
