#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

V2="$HOME/resume-husky-ufs-integration-v2.sh"
V3="$HOME/resume-husky-ufs-integration-v3.sh"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP="$V2.before-v3-menu-fix-$UTC"

[[ -f "$V2" ]] || {
    echo "ERROR: V2 not found: $V2"
    exit 1
}

[[ -f "$V3" ]] || {
    echo "ERROR: V3 not found: $V3"
    exit 1
}

bash -n "$V3"

cp -p "$V2" "$BACKUP"

python3 - "$V2" <<'PY'
from pathlib import Path
import os
import sys
import tempfile

path = Path(sys.argv[1])
text = path.read_text()

menu_marker = '  [9] Version checks'
menu_entry = (
    '  [10] UFS repository tests - V3 discovery and safe test execution'
)

case_marker = '            q|Q)'
case_entry = (
    '            10) "$HOME/resume-husky-ufs-integration-v3.sh" || true; '
    'pause_menu ;;\n'
)

if '[10] UFS repository tests' in text:
    raise SystemExit("ERROR: V3 menu entry already exists; no change made.")

if 'resume-husky-ufs-integration-v3.sh' in text:
    raise SystemExit("ERROR: V3 action reference already exists; inspect V2 manually.")

if text.count(menu_marker) != 1:
    raise SystemExit("ERROR: Could not uniquely identify Version checks menu line.")

if text.count(case_marker) != 1:
    raise SystemExit("ERROR: Could not uniquely identify q|Q case arm.")

lines = text.splitlines(keepends=True)

menu_indices = [
    i for i, line in enumerate(lines)
    if menu_marker in line
]
case_indices = [
    i for i, line in enumerate(lines)
    if line.lstrip().startswith(case_marker)
]

if len(menu_indices) != 1 or len(case_indices) != 1:
    raise SystemExit("ERROR: Menu structure changed; no modification made.")

lines.insert(menu_indices[0] + 1, menu_entry + '\n')

# Recalculate the quit-arm position after inserting the menu line.
case_index = next(
    i for i, line in enumerate(lines)
    if line.lstrip().startswith(case_marker)
)
lines.insert(case_index, case_entry)

updated = ''.join(lines)

fd, temp_name = tempfile.mkstemp(
    prefix=path.name + '.tmp.',
    dir=str(path.parent)
)
try:
    with os.fdopen(fd, 'w') as f:
        f.write(updated)
        f.flush()
        os.fsync(f.fileno())
    os.chmod(temp_name, path.stat().st_mode)
    os.replace(temp_name, path)
except Exception:
    try:
        os.unlink(temp_name)
    except FileNotFoundError:
        pass
    raise

print("V2 menu successfully updated.")
PY

bash -n "$V2"
bash -n "$V3"

echo
echo "===== VERIFYING V3 MENU INTEGRATION ====="

grep -n -E -C 2 \
    '\[10\] UFS repository tests|resume-husky-ufs-integration-v3.sh|q\|Q\)' \
    "$V2"

grep -Fq '[10] UFS repository tests' "$V2"
grep -Fq 'resume-husky-ufs-integration-v3.sh' "$V2"

echo
echo "V2 syntax: PASS"
echo "V3 syntax: PASS"
echo "Menu entry: PASS"
echo "V3 action reference: PASS"
echo "Backup: $BACKUP"
echo
echo "No repository source files changed."
echo "No device operations performed."
