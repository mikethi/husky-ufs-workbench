#!/usr/bin/env bash
# ============================================================
# HUSKY GS301 UFS INTEGRATION WORKBENCH - V2
#
# DESCRIPTION
# Versioned launcher and continuing integration workbench for
# Pixel 8 Pro Husky / Tensor G3 / GS301 UFS integration.
#
# VERSION HISTORY
# Original: Initial U-Boot sandbox build and dependency workflow.
# V1:       Preserved, byte-identical copy of the original script.
# V2:       Interactive menu, version launcher, source audits,
#           hardware integration audit, read-only UFS audit,
#           boot-flow audit, build validation and report viewer.
#
# SAFETY
# - Source repositories are inspected read-only by audit actions.
# - Build validation runs the original build script.
# - No phone flashing, rebooting, partition writes or UFS writes.
# - No boot-LU changes, firmware updates or signature bypass.
# - Publication is disabled unless explicitly configured.
# ============================================================

set -Eeuo pipefail
umask 077

ORIGINAL="$HOME/resume-husky-ufs-online-build.sh"
V1="$HOME/resume-husky-ufs-online-build-v1.sh"
V2="$HOME/resume-husky-ufs-integration-v2.sh"

ROOT="${HUSKY_UFS_ROOT:-}"
if [[ -z "$ROOT" ]]; then
    ROOT="$(find "$HOME" -maxdepth 1 -type d \
        -name 'husky-ufs-online-*' -print 2>/dev/null |
        sort | tail -n 1)"
fi
[[ -n "$ROOT" ]] || ROOT="$HOME/husky-ufs-online-workbench"

SOURCES="$ROOT/sources"
BUILD="$ROOT/build"
EVIDENCE="$ROOT/evidence"
REPORTS="$EVIDENCE/reports"
LOGDIR="$EVIDENCE/logs"

mkdir -p "$REPORTS" "$LOGDIR"

UTC="$(date -u +%Y%m%dT%H%M%SZ)"
SESSION_LOG="$LOGDIR/v2-session-$UTC.txt"
REPORT="$REPORTS/v2-report-$UTC.txt"

# Keep a full session transcript.
exec > >(tee -a "$SESSION_LOG") 2>&1
PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

log() { printf '[%s] %s\n' "$(date -u +%FT%TZ)" "$*"; }
pause_menu() {
    printf '\nAction complete. Press Enter to return to the menu...'
    read -r _
}
header() {
    clear 2>/dev/null || true
    cat <<'EOF'
============================================================
       HUSKY GS301 UFS INTEGRATION WORKBENCH
============================================================
Pixel 8 Pro Husky | Tensor G3 | GS301
Versioned build and integration workflow
============================================================
EOF
}
report_start() {
    {
        echo "HUSKY GS301 UFS INTEGRATION REPORT"
        echo "UTC: $(date -u +%FT%TZ)"
        echo "Workspace: $ROOT"
        echo "Original: $ORIGINAL"
        echo "V1: $V1"
        echo "V2: $V2"
        echo "Safety: no device writes, flashing or rebooting"
        echo
    } > "$REPORT"
}
report_add() {
    printf '%s\n' "$*" | tee -a "$REPORT"
}
repo_status() {
    local name="$1" dir="$2"
    report_add ""
    report_add "===== REPOSITORY: $name ====="
    if [[ ! -d "$dir/.git" ]]; then
        report_add "NOT FOUND: $dir"
        return 0
    fi
    report_add "PATH: $dir"
    report_add "ORIGIN: $(git -C "$dir" remote get-url origin 2>/dev/null || echo UNKNOWN)"
    report_add "HEAD: $(git -C "$dir" rev-parse HEAD 2>/dev/null || echo UNKNOWN)"
    report_add "BRANCH: $(git -C "$dir" branch --show-current 2>/dev/null || echo UNKNOWN)"
    report_add "WORKTREE:"
    git -C "$dir" status --short 2>&1 | tee -a "$REPORT" || true
}
scan_patterns() {
    local title="$1"
    shift
    report_add ""
    report_add "===== $title ====="
    local dir
    for dir in "$@"; do
        [[ -d "$dir" ]] || continue
        report_add "--- $dir ---"
        grep -RInE \
          --include='*.c' --include='*.h' --include='*.dts' \
          --include='*.dtsi' --include='Kconfig*' --include='Makefile' \
          --exclude-dir=.git --exclude-dir=build \
          'UFS|ufs|ufshcd|UFSHCI|UNIPRO|unipro|HSI2UFS|GATE_UFS|UFS_EMBD|boot.?lu|boot.?lun' \
          "$dir" 2>/dev/null | head -n 250 | tee -a "$REPORT" || true
    done
}
action_source_audit() {
    header
    report_start
    log "SOURCE AUDIT: U-Boot and Husky/Zuma source references"
    repo_status "upstream U-Boot" "$SOURCES/uboot"
    repo_status "pmos-husky" "$SOURCES/pmos-husky"
    repo_status "linux-omamobile" "$SOURCES/linux-omamobile"
    repo_status "omamobile" "$SOURCES/omamobile"
    repo_status "pixel-boot-control" "$SOURCES/pixel-boot-control"
    scan_patterns "UFS SOURCE SYMBOLS AND INTEGRATION REFERENCES" \
        "$SOURCES/uboot" "$SOURCES/pmos-husky" \
        "$SOURCES/linux-omamobile" "$SOURCES/omamobile" \
        "$SOURCES/pixel-boot-control"
    report_add ""
    report_add "Interpretation: matches are source references, not proof of"
    report_add "a complete GS301 U-Boot host-controller implementation."
    report_add "Review each match in its source context before implementation."
    log "Report: $REPORT"
}
action_hardware_audit() {
    header
    report_start
    log "HARDWARE INTEGRATION AUDIT"
    scan_patterns "CLOCK / RESET / PHY / POWER / PINCTRL REFERENCES" \
        "$SOURCES/uboot" "$SOURCES/pmos-husky" \
        "$SOURCES/linux-omamobile" "$SOURCES/omamobile"
    report_add ""
    report_add "HARDWARE ITEMS REQUIRING PRIMARY-SOURCE CONFIRMATION"
    report_add "- GS301 UFS host-controller register layout and compatible"
    report_add "- HCI, UniPro, UFSP and PHY initialization sequence"
    report_add "- Clock IDs, rates, parent selection and gating"
    report_add "- Reset, isolation, power-domain and regulator sequencing"
    report_add "- Reference-clock and HSI2UFS pin configuration"
    report_add "- DMA/IOMMU and addressability constraints"
    report_add "- Error handling, link startup and recovery"
    report_add ""
    report_add "No register writes or device operations are performed."
    log "Report: $REPORT"
}
action_ufs_audit() {
    header
    report_start
    log "READ-ONLY UFS SOFTWARE AND DISCOVERY AUDIT"
    scan_patterns "UFS CORE / HOST DRIVER / SCSI / LU REFERENCES" \
        "$SOURCES/uboot" "$SOURCES/linux-omamobile" \
        "$SOURCES/omamobile" "$SOURCES/pmos-husky"
    report_add ""
    report_add "READ-ONLY DISCOVERY CHECKLIST"
    report_add "1. Host controller initializes without changing storage."
    report_add "2. Link startup succeeds and reports negotiated parameters."
    report_add "3. Device and geometry descriptors can be read."
    report_add "4. LU descriptors and capacities can be enumerated."
    report_add "5. SCSI inquiry and read-only commands are validated."
    report_add "6. No write, format, sanitize, RPMB or boot-LU mutation."
    report_add ""
    report_add "UFS write access is not enabled or tested by this action."
    log "Report: $REPORT"
}
action_boot_audit() {
    header
    report_start
    log "BOOT FLOW AND BOOT-LU AUDIT"
    scan_patterns "BOOT FLOW / PARTITION / BOOT-LU REFERENCES" \
        "$SOURCES/uboot" "$SOURCES/linux-omamobile" \
        "$SOURCES/omamobile" "$SOURCES/pixel-boot-control" \
        "$SOURCES/pmos-husky"
    report_add ""
    report_add "BOOT READINESS GATES"
    report_add "1. GS301 UFS host driver is implemented and reviewed."
    report_add "2. Controller, PHY, clocks and power sequence are verified."
    report_add "3. Read-only device and LU enumeration succeeds."
    report_add "4. Boot-LU semantics are confirmed from primary sources."
    report_add "5. Boot image loading and handoff are validated."
    report_add "6. Recovery path and rollback strategy are documented."
    report_add "7. Test boot is separately authorized."
    report_add ""
    report_add "This action does not select or modify a boot LU."
    log "Report: $REPORT"
}
action_build_validation() {
    header
    report_start
    log "BUILD VALIDATION"
    if [[ ! -x "$ORIGINAL" ]]; then
        report_add "ERROR: Original build script missing or not executable."
        return 1
    fi
    report_add "Running original build workflow: $ORIGINAL"
    report_add "This builds host-side sandbox output; it does not test phone boot."
    set +e
    bash "$ORIGINAL" 2>&1 | tee -a "$REPORT"
    local rc=${PIPESTATUS[0]}
    set -e
    report_add "Original build script exit status: $rc"
    log "Build validation exit status: $rc"
    return "$rc"
}
action_versions() {
    header
    report_start
    log "VERSION AND INTEGRITY CHECK"
    for f in "$ORIGINAL" "$V1" "$V2"; do
        if [[ -f "$f" ]]; then
            report_add "FILE: $f"
            report_add "SHA256: $(sha256sum "$f" | awk '{print $1}')"
            report_add "MODE: $(stat -c '%a' "$f")"
        else
            report_add "MISSING: $f"
        fi
    done
    if [[ -f "$ORIGINAL" && -f "$V1" ]]; then
        if cmp -s "$ORIGINAL" "$V1"; then
            report_add "V1 byte-identical to original: YES"
        else
            report_add "V1 byte-identical to original: NO"
        fi
    fi
    bash -n "$ORIGINAL" && report_add "Original syntax: PASS"
    bash -n "$V1" && report_add "V1 syntax: PASS"
    bash -n "$V2" && report_add "V2 syntax: PASS"
    log "Report: $REPORT"
}
action_reports() {
    header
    echo "REPORTS: $REPORTS"
    echo "LOGS:    $LOGDIR"
    echo
    find "$REPORTS" "$LOGDIR" -maxdepth 1 -type f \
        -printf '%TY-%Tm-%Td %TH:%TM  %p\n' 2>/dev/null |
        sort -r | head -n 80
    echo
    read -r -p "Enter a report/log path to view, or Enter to return: " selected
    if [[ -n "$selected" ]]; then
        case "$selected" in
            "$REPORTS"/*|"$LOGDIR"/*)
                [[ -f "$selected" ]] && less "$selected" || echo "File not found."
                ;;
            *) echo "Path rejected: choose a file under reports or logs." ;;
        esac
    fi
}
action_run_original() {
    header
    log "Launching original build script."
    bash "$ORIGINAL"
}
action_run_v1() {
    header
    log "Launching V1 preserved build script."
    bash "$V1"
}
action_run_v2_checks() {
    action_versions
}

# V2 is now a reusable action library.
# Launch the shared interactive interface with: bash "$HOME/menu.sh"
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "V2 is an action library; launch the shared menu instead:"
    echo "  bash \"$HOME/menu.sh\""
    exit 2
fi
