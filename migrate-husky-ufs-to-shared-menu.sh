#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

V2="$HOME/resume-husky-ufs-integration-v2.sh"
V3="$HOME/resume-husky-ufs-integration-v3.sh"
MENU="$HOME/menu.sh"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"

[[ -f "$V2" ]] || { echo "ERROR: Missing V2: $V2"; exit 1; }
[[ -f "$V3" ]] || { echo "ERROR: Missing V3: $V3"; exit 1; }

bash -n "$V2"
bash -n "$V3"

BACKUP_V2="$V2.before-menu-extraction-$UTC"
BACKUP_V3="$V3.before-menu-extraction-$UTC"
cp -p "$V2" "$BACKUP_V2"
cp -p "$V3" "$BACKUP_V3"

if [[ -e "$MENU" ]]; then
    cp -p "$MENU" "$MENU.before-menu-extraction-$UTC"
fi

# Build the shared menu. V2 supplies the existing action functions.
cat > "$MENU" <<'MENUSCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

V2="$HOME/resume-husky-ufs-integration-v2.sh"
V3="$HOME/resume-husky-ufs-integration-v3.sh"
ORIGINAL="$HOME/resume-husky-ufs-online-build.sh"
V1="$HOME/resume-husky-ufs-online-build-v1.sh"

[[ -f "$V2" ]] || { echo "Missing V2 action library: $V2"; exit 1; }
[[ -f "$V3" ]] || { echo "Missing V3 UFS test: $V3"; exit 1; }

# Load V2 functions and its workspace/report configuration.
source "$V2"

menu() {
    while true; do
        header
        cat <<'EOF'

HUSKY UFS / U-BOOT WORKBENCH
Central menu - menu.sh

VERSIONED SCRIPTS
  [0] Original - Initial U-Boot sandbox build workflow
  [1] V1       - Preserved copy of the original build script
  [2] V2       - Integration audit and action library checks

INTEGRATION ACTIONS
  [3] Source audit       - U-Boot / Husky / Zuma UFS implementation
  [4] Hardware audit     - GS301 clocks, reset, PHY, power and pinctrl
  [5] UFS audit          - Read-only discovery and LU enumeration
  [6] Boot audit         - Boot-LU semantics and boot-flow readiness
  [7] Build validation   - Run the original sandbox build workflow
  [8] Reports            - View timestamped reports and session logs
  [9] Version checks     - Syntax, hashes and V1 identity check
  [10] UFS repository tests - V3 test discovery and safe execution

  [Q] Quit

V2 contains reusable actions; it no longer owns the menu.
V3 is a standalone UFS test action.
No physical-device writes, flashing or rebooting are performed.
EOF

        printf '\nSelect an action (0-10, Q): '
        IFS= read -r choice || choice=q
        choice="${choice//[[:space:]]/}"

        case "$choice" in
            0) action_run_original || true; pause_menu ;;
            1) action_run_v1 || true; pause_menu ;;
            2) action_run_v2_checks || true; pause_menu ;;
            3) action_source_audit || true; pause_menu ;;
            4) action_hardware_audit || true; pause_menu ;;
            5) action_ufs_audit || true; pause_menu ;;
            6) action_boot_audit || true; pause_menu ;;
            7) action_build_validation || true; pause_menu ;;
            8) action_reports || true; pause_menu ;;
            9) action_versions || true; pause_menu ;;
            10) bash "$V3" || true; pause_menu ;;
            q|Q) log "User selected Quit."; break ;;
            *) echo "Invalid selection: $choice"; sleep 1 ;;
        esac
    done
}

log "Central menu starting."
log "V2 action library: $V2"
log "V3 UFS test action: $V3"
menu
log "Central menu exited."
MENUSCRIPT

chmod 700 "$MENU"
bash -n "$MENU"

# Convert V2 into an action library by removing its menu and
# final interactive startup, while preserving all earlier functions.
python3 - "$V2" <<'PY'
from pathlib import Path
import os
import tempfile
import sys

p = Path(sys.argv[1])
text = p.read_text()

marker = "\nmenu() {"
if text.count(marker) != 1:
    raise SystemExit(
        "ERROR: Expected exactly one V2 menu() definition. "
        "V2 was not modified."
    )

# Everything from menu() onward is the interactive menu and its
# startup calls. All preceding action functions are preserved.
library = text.split(marker, 1)[0].rstrip() + """

# V2 is now a reusable action library.
# Launch the shared interactive interface with: bash "$HOME/menu.sh"
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "V2 is an action library; launch the shared menu instead:"
    echo "  bash \\"$HOME/menu.sh\\""
    exit 2
fi
"""

fd, temp = tempfile.mkstemp(prefix=p.name + ".tmp.", dir=str(p.parent))
try:
    with os.fdopen(fd, "w") as f:
        f.write(library)
        f.flush()
        os.fsync(f.fileno())
    os.chmod(temp, p.stat().st_mode)
    os.replace(temp, p)
except Exception:
    try:
        os.unlink(temp)
    except FileNotFoundError:
        pass
    raise

print("V2 menu loop removed; action functions preserved.")
PY

chmod 700 "$V2" "$V3" "$MENU"

echo
echo "===== SYNTAX CHECKS ====="
bash -n "$V2"
echo "V2 action library: PASS"
bash -n "$V3"
echo "V3 UFS test action: PASS"
bash -n "$MENU"
echo "Central menu: PASS"

echo
echo "===== STRUCTURE CHECKS ====="
if grep -Eq '^menu\(\)' "$V2"; then
    echo "FAIL: V2 still defines a menu."
    exit 1
fi

if grep -Fq 'resume-husky-ufs-integration-v3.sh' "$V2"; then
    echo "FAIL: V2 still dispatches V3."
    exit 1
fi

grep -Fq 'source "$V2"' "$MENU"
grep -Fq '10) bash "$V3"' "$MENU"
grep -Fq 'IFS= read -r choice' "$MENU"

echo "V2 menu removed: PASS"
echo "V3 dispatch moved to menu.sh: PASS"
echo "Multi-digit menu input: PASS"

echo
echo "===== FILES ====="
ls -l "$MENU" "$V2" "$V3"
echo
echo "V2 backup: $BACKUP_V2"
echo "V3 backup: $BACKUP_V3"
echo "Central menu: $MENU"
echo
echo "No repository source files changed."
echo "No device operations performed."
echo
echo "Launch the workbench with:"
echo "  bash \"$MENU\""
