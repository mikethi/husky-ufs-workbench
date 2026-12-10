#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

ROOT="${HUSKY_UFS_ROOT:-$HOME/husky-ufs-online-20261210T081133Z}"
UBOOT="$ROOT/sources/uboot"
EVIDENCE="$ROOT/evidence"
BRANCH="contrib/husky-ufs-workbench"
DEST_REL="tools/husky-ufs-workbench"
DEST="$UBOOT/$DEST_REL"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT="$EVIDENCE/uboot-workbench-install-$STAMP.txt"

SCRIPTS=(
  menu.sh
  resume-husky-ufs-online-build.sh
  resume-husky-ufs-online-build-v1.sh
  resume-husky-ufs-integration-v2.sh
  resume-husky-ufs-integration-v3.sh
  patch-resume-husky-ufs-build-deps.sh
  migrate-husky-ufs-to-shared-menu.sh
  inspect-husky-ufs-uboot-commit.sh
  audit-husky-ufs-commit-payload.sh
  audit-husky-ufs-script-paths.sh
)

mkdir -p "$EVIDENCE"
exec > >(tee "$REPORT") 2>&1

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

echo "=================================================="
echo "HUSKY UFS WORKBENCH INSTALLATION INTO U-BOOT"
echo "=================================================="
echo "Workspace: $ROOT"
echo "U-Boot:    $UBOOT"
echo "Branch:    $BRANCH"
echo "Install:   $DEST"
echo "Mode:      local installation and validation only"
echo "Forbidden: staging, committing, pushing, flashing, device writes"

[[ -d "$UBOOT/.git" ]] || fail "U-Boot Git repository missing."
[[ -d "$EVIDENCE" ]] || fail "Workspace evidence directory missing."
[[ "$(git -C "$UBOOT" branch --show-current)" == "main" ]] ||
  fail "Expected U-Boot main before creating contribution branch."

ORIGIN="$(git -C "$UBOOT" remote get-url origin)"
[[ "$ORIGIN" == "https://github.com/u-boot/u-boot.git" ]] ||
  fail "Unexpected U-Boot origin: $ORIGIN"

HEAD_BEFORE="$(git -C "$UBOOT" rev-parse HEAD)"
echo "Origin: $ORIGIN"
echo "Starting HEAD: $HEAD_BEFORE"

if [[ -n "$(git -C "$UBOOT" status --porcelain)" ]]; then
  git -C "$UBOOT" status --short
  fail "U-Boot worktree is not clean. Refusing to proceed."
fi

if git -C "$UBOOT" show-ref --verify --quiet "refs/heads/$BRANCH"; then
  fail "Branch already exists. Inspect it before proceeding."
fi

[[ ! -e "$DEST" ]] || fail "Destination already exists: $DEST"

echo
echo "=== VERIFY REQUIRED SCRIPT INPUTS ==="
for name in \
  menu.sh \
  resume-husky-ufs-online-build.sh \
  resume-husky-ufs-online-build-v1.sh \
  resume-husky-ufs-integration-v2.sh \
  resume-husky-ufs-integration-v3.sh; do
  [[ -f "$HOME/$name" ]] || fail "Required script missing: $HOME/$name"
  bash -n "$HOME/$name" || fail "Syntax error in $HOME/$name"
  sha256sum "$HOME/$name"
done

echo
echo "=== VERIFY INTENTIONAL CURRENT/V1 IDENTITY ==="
CURRENT_HASH="$(sha256sum "$HOME/resume-husky-ufs-online-build.sh" | awk '{print $1}')"
V1_HASH="$(sha256sum "$HOME/resume-husky-ufs-online-build-v1.sh" | awk '{print $1}')"
[[ "$CURRENT_HASH" == "$V1_HASH" ]] ||
  fail "Current build script and V1 are no longer identical; inspect before packaging."
echo "Confirmed: current build script and V1 are identical snapshots."
echo "$CURRENT_HASH"

echo
echo "=== CREATE DEDICATED CONTRIBUTION BRANCH ==="
git -C "$UBOOT" switch -c "$BRANCH"
[[ "$(git -C "$UBOOT" rev-parse HEAD)" == "$HEAD_BEFORE" ]] ||
  fail "HEAD changed while creating branch."

echo
echo "=== CREATE WORKBENCH LAYOUT ==="
mkdir -p "$DEST/evidence"

echo
echo "=== COPY WORKBENCH SCRIPTS ==="
for name in "${SCRIPTS[@]}"; do
  if [[ -f "$HOME/$name" ]]; then
    install -m 700 "$HOME/$name" "$DEST/$name"
    echo "INSTALLED $name"
  else
    echo "OPTIONAL SCRIPT NOT PRESENT: $name"
  fi
done

echo
echo "=== COPY REPORTS AND EVIDENCE ==="
# Copy the evidence tree as-is. Do not copy build products or source repositories.
cp -a "$EVIDENCE/." "$DEST/evidence/"
echo "Evidence copied from: $EVIDENCE"

echo
echo "=== MAKE SCRIPT REFERENCES RELOCATABLE ==="
python3 - "$DEST" <<'PY'
from pathlib import Path
import re
import sys

dest = Path(sys.argv[1]).resolve()
names = [
    "menu.sh",
    "resume-husky-ufs-online-build.sh",
    "resume-husky-ufs-online-build-v1.sh",
    "resume-husky-ufs-integration-v2.sh",
    "resume-husky-ufs-integration-v3.sh",
    "patch-resume-husky-ufs-build-deps.sh",
    "migrate-husky-ufs-to-shared-menu.sh",
    "inspect-husky-ufs-uboot-commit.sh",
    "audit-husky-ufs-commit-payload.sh",
    "audit-husky-ufs-script-paths.sh",
]

for name in names:
    path = dest / name
    if not path.is_file():
        continue

    content = path.read_text()
    original = content

    # Resolve references to companion scripts from the installed directory.
    for peer in names:
        content = content.replace(f"$HOME/{peer}", f"$SCRIPT_DIR/{peer}")
        content = content.replace(f"${{HOME}}/{peer}", f"$SCRIPT_DIR/{peer}")

    # Add a physical script-directory anchor after strict-mode setup.
    if "SCRIPT_DIR=" not in content:
        match = re.search(
            r"(?m)^set -Eeuo pipefail[ \t]*\n",
            content
        )
        if match:
            anchor = (
                'SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" '
                '&& pwd -P)"\n'
            )
            content = content[:match.end()] + anchor + content[match.end():]

    if content != original:
        path.write_text(content)
        print(f"UPDATED companion paths: {name}")
    else:
        print(f"NO companion-path edits needed: {name}")
PY

echo
echo "=== SET EXECUTABLE PERMISSIONS ==="
find "$DEST" -maxdepth 1 -type f -name '*.sh' -exec chmod 700 {} +

echo
echo "=== INSTALLED SCRIPT SYNTAX CHECK ==="
while IFS= read -r -d '' f; do
  bash -n "$f" || fail "Syntax check failed: $f"
  echo "SYNTAX_OK ${f#$DEST/}"
done < <(find "$DEST" -maxdepth 1 -type f -name '*.sh' -print0)

echo
echo "=== CHECK FOR OLD COMPANION SCRIPT PATHS ==="
if grep -RInE \
  '\$HOME/(menu\.sh|resume-husky-ufs-online-build(-v1)?\.sh|resume-husky-ufs-integration-v[23]\.sh)' \
  "$DEST" --include='*.sh'; then
  fail "Old HOME-based companion-script references remain."
else
  echo "No old HOME-based companion-script references found."
fi

echo
echo "=== VERIFY INSTALLED CURRENT/V1 IDENTITY ==="
INSTALLED_CURRENT="$(sha256sum "$DEST/resume-husky-ufs-online-build.sh" | awk '{print $1}')"
INSTALLED_V1="$(sha256sum "$DEST/resume-husky-ufs-online-build-v1.sh" | awk '{print $1}')"
[[ "$INSTALLED_CURRENT" == "$INSTALLED_V1" ]] ||
  fail "Installed current/V1 copies differ."
echo "Installed current and V1 remain identical: $INSTALLED_CURRENT"

echo
echo "=== CHECK MENU COMPANION REFERENCES ==="
grep -nE 'SCRIPT_DIR|resume-husky-ufs-integration-v2|resume-husky-ufs-integration-v3|resume-husky-ufs-online-build' \
  "$DEST/menu.sh" || true

echo
echo "=== TEST MENU FROM OUTSIDE THE REPOSITORY ==="
(
  cd /tmp
  printf 'q\n' | timeout 30s bash "$DEST/menu.sh"
) || fail "Menu smoke test failed when launched from /tmp."

echo
echo "=== POST-INSTALL PATH RESOLUTION AUDIT ==="
python3 - "$DEST" "$ROOT" <<'PY'
from pathlib import Path
import re
import sys

dest = Path(sys.argv[1]).resolve()
workspace = Path(sys.argv[2]).resolve()
script_names = {
    "menu.sh",
    "resume-husky-ufs-online-build.sh",
    "resume-husky-ufs-online-build-v1.sh",
    "resume-husky-ufs-integration-v2.sh",
    "resume-husky-ufs-integration-v3.sh",
}
issues = 0

print("Installed workbench:", dest)
print("External workspace:", workspace)

for path in sorted(dest.glob("*.sh")):
    text = path.read_text()
    print(f"\n[{path.name}]")

    if "SCRIPT_DIR=" in text:
        print("  script directory anchor: present")
    else:
        print("  script directory anchor: absent (review if it calls companion scripts)")

    for lineno, line in enumerate(text.splitlines(), 1):
        if re.search(r"\$HOME/(menu\.sh|resume-husky-ufs-.*\.sh)", line):
            print(f"  ISSUE line {lineno}: stale HOME companion reference")
            issues += 1

        if "/home/builder/" in line:
            print(f"  REVIEW line {lineno}: fixed builder path")
            issues += 1

        if re.search(r'(^|[;&|[:space:]])cd[[:space:]]+["' + "'" + r']?\$HOME["' + "'" + r']?([;&|[:space:]]|$)', line):
            print(f"  REVIEW line {lineno}: HOME-relative working directory")

print("\nExternal source repositories:")
for name in (
    "uboot",
    "pmos-husky",
    "linux-omamobile",
    "omamobile",
    "pixel-boot-control",
):
    path = workspace / "sources" / name
    print(f"  {'FOUND' if (path / '.git').exists() else 'MISSING'} {path}")

if issues:
    print(f"\nPath audit found {issues} item(s) requiring review.")
    sys.exit(2)

print("\nNo stale companion paths or fixed /home/builder references detected.")
PY
PATH_AUDIT_STATUS=$?
if (( PATH_AUDIT_STATUS != 0 )); then
  fail "Post-install path audit requires manual review. Do not commit."
fi

echo
echo "=== CREDENTIAL MARKER SCAN ==="
PATTERN='(-----BEGIN ([A-Z ]+ )?PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16})'
FOUND=0
while IFS= read -r -d '' f; do
  if grep -IEni "$PATTERN" "$f" >/dev/null 2>&1; then
    COUNT="$(grep -IEni "$PATTERN" "$f" 2>/dev/null | wc -l)"
    echo "REVIEW_REQUIRED $f ($COUNT matching line(s); values suppressed)"
    FOUND=$((FOUND + 1))
  fi
done < <(find "$DEST" -type f -print0)

if (( FOUND > 0 )); then
  fail "Credential marker scan needs manual review."
fi
echo "No credential-marker matches detected."

echo
echo "=== WRITE PAYLOAD MANIFEST ==="
(
  cd "$DEST"
  find . -type f ! -name SHA256SUMS -print0 |
    sort -z |
    xargs -0 -r sha256sum > SHA256SUMS
)
echo "Manifest: $DEST/SHA256SUMS"

echo
echo "=== FINAL REPOSITORY STATUS ==="
git -C "$UBOOT" status --short --branch
git -C "$UBOOT" diff --stat
git -C "$UBOOT" diff --cached --stat

echo
echo "=== INSTALLED PAYLOAD SUMMARY ==="
find "$DEST" -type f -printf '%s\t%P\n' | sort -n
du -sh "$DEST"

echo
echo "=================================================="
echo "INSTALLATION AND VALIDATION COMPLETE"
echo "=================================================="
echo "Branch: $BRANCH"
echo "Payload: $DEST"
echo "Install report: $REPORT"
echo
echo "No files were staged."
echo "No commit was created."
echo "Nothing was pushed."
echo "Review the installed path audit and Git diff before committing."
