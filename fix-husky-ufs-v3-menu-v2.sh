#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

V2="$HOME/resume-husky-ufs-integration-v2.sh"
V3="$HOME/resume-husky-ufs-integration-v3.sh"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP="$V2.before-v3-menu-v2-$UTC"

[[ -f "$V2" && -f "$V3" ]] || {
    echo "ERROR: V2 or V3 is missing."
    exit 1
}

bash -n "$V2"
bash -n "$V3"
cp -p "$V2" "$BACKUP"

python3 - "$V2" <<'PY'
from pathlib import Path
import os
import tempfile
import sys

p = Path(sys.argv[1])
lines = p.read_text().splitlines(keepends=True)

if any("[10] UFS repository tests" in x for x in lines):
    raise SystemExit("V3 menu entry already exists; refusing duplicate.")

if any("resume-husky-ufs-integration-v3.sh" in x for x in lines):
    raise SystemExit("V3 action already exists; refusing duplicate.")

menu = [i for i, x in enumerate(lines)
        if "[9] Version checks" in x]

quit_arm = [i for i, x in enumerate(lines)
            if x.strip().startswith("q|Q)")]

if len(menu) != 1 or len(quit_arm) != 1:
    raise SystemExit(
        f"Unexpected menu structure: version-lines={len(menu)}, "
        f"quit-arms={len(quit_arm)}. No changes written."
    )

lines.insert(
    menu[0] + 1,
    "  [10] UFS repository tests - V3 discovery and safe test execution\n"
)

quit_index = next(
    i for i, x in enumerate(lines) if x.strip().startswith("q|Q)")
)

lines.insert(
    quit_index,
    '            10) "$HOME/resume-husky-ufs-integration-v3.sh" || true; pause_menu ;;\n'
)

updated = "".join(lines)

fd, tmp = tempfile.mkstemp(prefix=p.name + ".tmp.", dir=str(p.parent))
try:
    with os.fdopen(fd, "w") as f:
        f.write(updated)
        f.flush()
        os.fsync(f.fileno())
    os.chmod(tmp, p.stat().st_mode)
    os.replace(tmp, p)
except Exception:
    try:
        os.unlink(tmp)
    except FileNotFoundError:
        pass
    raise

print("Inserted V3 menu entry and action.")
PY

bash -n "$V2"
bash -n "$V3"

grep -n -E -C 2 \
  '\[10\] UFS repository tests|resume-husky-ufs-integration-v3.sh|q\|Q\)' \
  "$V2"

grep -Fq '[10] UFS repository tests' "$V2"
grep -Fq 'resume-husky-ufs-integration-v3.sh' "$V2"

echo "V2 syntax: PASS"
echo "V3 syntax: PASS"
echo "Menu integration: PASS"
echo "Backup: $BACKUP"
echo "No source repositories or device state changed."
