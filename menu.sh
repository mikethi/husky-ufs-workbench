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

  [11] Omarchy boot tests - inspect local Omarchy boot test runner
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
            11) HUSKY_UFS_ROOT="${ROOT:-}" bash "$HOME/omarchy-boot-tests.sh" || true; pause_menu ;;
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
