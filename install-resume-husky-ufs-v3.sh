#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

V2="$HOME/resume-husky-ufs-integration-v2.sh"
V3="$HOME/resume-husky-ufs-integration-v3.sh"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"

if [[ ! -f "$V2" ]]; then
    echo "ERROR: V2 menu not found: $V2"
    exit 1
fi

if [[ -e "$V3" ]]; then
    echo "ERROR: V3 already exists; refusing to overwrite: $V3"
    exit 1
fi

cat > "$V3" <<'V3SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
UTC="$(date -u +%Y%m%dT%H%M%SZ)"

ROOT="${HUSKY_UFS_ROOT:-}"
if [[ -z "$ROOT" ]]; then
    ROOT="$(
        find "$HOME" -maxdepth 1 -type d \
            -name 'husky-ufs-online-*' -print |
        sort | tail -n 1
    )"
fi

if [[ -z "$ROOT" || ! -d "$ROOT/sources" ]]; then
    echo "ERROR: Cannot locate Husky UFS workspace."
    exit 2
fi

EVIDENCE="$ROOT/evidence"
REPORTS="$EVIDENCE/reports"
LOGS="$EVIDENCE/logs"
mkdir -p "$REPORTS" "$LOGS"

LOG="$LOGS/v3-ufs-tests-$UTC.txt"
REPORT="$REPORTS/v3-ufs-test-report-$UTC.txt"

exec > >(tee -a "$LOG") 2>&1
set -x

report() {
    printf '%s\n' "$*" | tee -a "$REPORT"
}

: > "$REPORT"

echo "=========================================================="
echo "V3 - UFS REPOSITORY TEST INTEGRATION"
echo "=========================================================="
echo "UTC: $UTC"
echo "Workspace: $ROOT"
echo "Report: $REPORT"
echo "Log: $LOG"
echo
echo "SAFETY POLICY:"
echo "- No source repository modifications."
echo "- No fetch, clone, commit, push or upload."
echo "- No sudo or elevated commands."
echo "- No device connection, flash, reboot or partition writes."
echo "- Do not run tests that may write to physical UFS."
echo "- Sandbox tests only when a matching test is identified."
echo

report "V3 UFS TEST REPORT"
report "UTC: $UTC"
report "WORKSPACE: $ROOT"
report "POLICY: READ-ONLY SOURCE AUDIT; NO DEVICE WRITES"
report ""

UBOOT="$ROOT/sources/uboot"
OUT="$ROOT/build/sandbox"
UBOOT_BIN="$OUT/u-boot"

if [[ ! -d "$UBOOT/.git" && ! -f "$UBOOT/.git" ]]; then
    report "ERROR: U-Boot repository not found at $UBOOT"
    exit 2
fi

report "===== REPOSITORY INVENTORY ====="

while IFS= read -r -d '' dir; do
    if git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        name="${dir##*/}"
        head="$(git -C "$dir" rev-parse HEAD)"
        branch="$(git -C "$dir" branch --show-current)"
        origin="$(git -C "$dir" remote get-url origin 2>/dev/null || true)"
        report ""
        report "REPOSITORY: $name"
        report "PATH: $dir"
        report "ORIGIN: $origin"
        report "BRANCH: $branch"
        report "HEAD: $head"
        if [[ -z "$(git -C "$dir" status --porcelain)" ]]; then
            report "WORKTREE: CLEAN"
        else
            report "WORKTREE: HAS LOCAL CHANGES (PRESERVED)"
        fi
    fi
done < <(find "$ROOT/sources" -mindepth 1 -maxdepth 1 -type d -print0)

report ""
report "===== UFS TEST DISCOVERY ====="

DISCOVERY="$ROOT/evidence/v3-ufs-discovery-$UTC"
mkdir -p "$DISCOVERY"

# Find test-related files whose names explicitly identify UFS.
find "$ROOT/sources" \
    -path '*/.git' -prune -o \
    -type f \( \
        -iname '*ufs*test*' -o \
        -iname '*test*ufs*' -o \
        -iname '*ufs*spec*' -o \
        -iname '*spec*ufs*' \
    \) -print > "$DISCOVERY/ufs-named-tests.txt"

report "UFS-NAMED TEST FILES:"
if [[ -s "$DISCOVERY/ufs-named-tests.txt" ]]; then
    while IFS= read -r f; do report "$f"; done \
        < "$DISCOVERY/ufs-named-tests.txt"
else
    report "NONE FOUND BY FILENAME"
fi

# Find test files mentioning UFS, even when the filename is generic.
find "$ROOT/sources" \
    -path '*/.git' -prune -o \
    -type f \( \
        -path '*/test/*' -o \
        -path '*/tests/*' -o \
        -path '*/pytest/*' \
    \) \
    \( -iname '*.c' -o -iname '*.h' -o -iname '*.py' \
       -o -iname '*.sh' -o -iname 'Makefile' \) \
    -print0 |
while IFS= read -r -d '' f; do
    if grep -Iqil 'ufs' "$f" >/dev/null 2>&1; then
        printf '%s\n' "$f"
    fi
done > "$DISCOVERY/ufs-referenced-test-files.txt"

report ""
report "TEST FILES REFERENCING UFS:"
if [[ -s "$DISCOVERY/ufs-referenced-test-files.txt" ]]; then
    while IFS= read -r f; do report "$f"; done \
        < "$DISCOVERY/ufs-referenced-test-files.txt"
else
    report "NONE FOUND"
fi

report ""
report "===== U-BOOT UFS UNIT TEST REGISTRATION ====="

: > "$DISCOVERY/uboot-ufs-unit-tests.txt"

if [[ -d "$UBOOT/test" ]]; then
    while IFS= read -r -d '' f; do
        if grep -Iq 'ufs' "$f" 2>/dev/null &&
           grep -Eq 'DM_TEST|UNIT_TEST|UFS_TEST|TEST_SUITE' "$f"; then
            printf '%s\n' "$f" >> "$DISCOVERY/uboot-ufs-unit-tests.txt"
        fi
    done < <(
        find "$UBOOT/test" -type f \
            \( -name '*.c' -o -name '*.h' \) -print0
    )
fi

if [[ -s "$DISCOVERY/uboot-ufs-unit-tests.txt" ]]; then
    while IFS= read -r f; do
        report "REGISTERED-TEST-CANDIDATE: $f"
        grep -nEi 'ufs|DM_TEST|UNIT_TEST|UFS_TEST|TEST_SUITE' "$f" |
            head -n 80 | while IFS= read -r line; do
                report "  $line"
            done
    done < "$DISCOVERY/uboot-ufs-unit-tests.txt"
else
    report "NO UFS-REFERENCING U-BOOT UNIT TEST REGISTRATION FOUND"
fi

report ""
report "===== UFS DRIVER AND TEST DOCUMENTATION ====="

for path in \
    "$UBOOT/drivers/ufs" \
    "$UBOOT/test" \
    "$ROOT/sources/pmos-husky" \
    "$ROOT/sources/linux-omamobile"; do
    if [[ -d "$path" ]]; then
        report ""
        report "INSPECTING: $path"
        find "$path" -maxdepth 5 -type f \
            \( -iname '*ufs*' -o -iname '*test*' -o -iname 'README*' \) \
            -print | head -n 100 |
        while IFS= read -r f; do report "  $f"; done
    fi
done

report ""
report "===== TEST EXECUTION DECISION ====="

# Execute only a registered U-Boot DM UFS test when the existing
# sandbox binary and a matching registered test are both present.
if [[ -s "$DISCOVERY/uboot-ufs-unit-tests.txt" &&
      -x "$UBOOT_BIN" ]]; then

    report "MATCHING UFS UNIT TEST SOURCE AND SANDBOX BINARY FOUND."
    report "Attempting the U-Boot sandbox DM UFS test selector."
    report "COMMAND: $UBOOT_BIN -T -c 'ut dm ufs'"

    set +e
    (
        cd "$OUT"
        timeout 180 "$UBOOT_BIN" -T -c "ut dm ufs"
    ) 2>&1 | tee "$DISCOVERY/uboot-ut-dm-ufs-output.txt"
    rc=${PIPESTATUS[0]}
    set -e

    report "U-BOOT UFS UNIT TEST EXIT CODE: $rc"
    if (( rc == 0 )); then
        report "RESULT: COMMAND PASSED"
    else
        report "RESULT: COMMAND FAILED OR TEST SELECTOR UNSUPPORTED"
    fi

elif [[ ! -x "$UBOOT_BIN" ]]; then
    report "SKIPPED: SANDBOX BINARY NOT PRESENT: $UBOOT_BIN"
    report "Build or locate the sandbox binary before running U-Boot tests."
else
    report "SKIPPED: NO MATCHING UFS UNIT TEST REGISTRATION IDENTIFIED."
    report "No generic test command will be substituted for the repository's own UFS tests."
fi

report ""
report "===== PYTEST DISCOVERY ====="

if [[ -f "$UBOOT/test/py/test.py" ]]; then
    report "U-BOOT PYTEST RUNNER FOUND: $UBOOT/test/py/test.py"
    if find "$UBOOT/test/py/tests" -type f \
        \( -iname '*ufs*' -o -iname '*storage*' \) \
        -print -quit 2>/dev/null | grep -q .; then
        report "POTENTIAL UFS/STORAGE PYTEST FILE FOUND."
        report "Not automatically executed: test selection and side effects require inspection."
    else
        report "No UFS-named pytest module found."
    fi
else
    report "U-BOOT PYTEST RUNNER NOT FOUND."
fi

report ""
report "===== FINAL CLASSIFICATION ====="
report "DISCOVERED TEST FILE LIST: $DISCOVERY"
report "REPORT: $REPORT"
report "EXECUTION LOG: $LOG"
report ""
report "A sandbox result does not prove GS301 hardware UFS operation."
report "Hardware-dependent tests remain NOT RUN."
report "No physical UFS writes were attempted."
report "V3 COMPLETE"

echo
echo "V3 completed."
echo "Report: $REPORT"
echo "Log: $LOG"
echo "Discovery: $DISCOVERY"
V3SCRIPT

chmod 700 "$V3"
bash -n "$V3"

BACKUP="$V2.before-v3-$UTC"
cp -p "$V2" "$BACKUP"

python3 - "$V2" "$V3" <<'PY'
from pathlib import Path
import re
import sys

v2 = Path(sys.argv[1])
v3 = Path(sys.argv[2])
text = v2.read_text()

menu_entry = '    echo "  [10] UFS repository tests - V3 read-only discovery and sandbox test"\n'
case_entry = (
    '        10)\n'
    '            "$HOME/resume-husky-ufs-integration-v3.sh"\n'
    '            read -r -p "Press Enter to return to the menu..." _\n'
    '            ;;\n'
)

if "[10] UFS repository tests" in text or "resume-husky-ufs-integration-v3.sh" in text:
    raise SystemExit("V2 already appears to contain a V3 menu entry; refusing duplicate patch.")

lines = text.splitlines(keepends=True)

menu_candidates = [
    i for i, line in enumerate(lines)
    if "Version checks" in line
]
if len(menu_candidates) != 1:
    raise SystemExit(
        f"Could not uniquely identify V2 menu's Version checks entry "
        f"(found {len(menu_candidates)}). V2 backup preserved; no menu change made."
    )

# Add the new menu line immediately after the existing Version checks line.
idx = menu_candidates[0]
lines.insert(idx + 1, menu_entry)

# Find the quit case arm and add option 10 immediately before it.
quit_pattern = re.compile(r'^\s*(?:q\|Q|Q\|q|[Qq])\)\s*$')
quit_candidates = [
    i for i, line in enumerate(lines)
    if quit_pattern.match(line.rstrip("\n"))
]
if len(quit_candidates) != 1:
    raise SystemExit(
        f"Could not uniquely identify V2 quit case arm "
        f"(found {len(quit_candidates)}). V2 backup preserved; "
        f"menu insertion was not written."
    )

qidx = quit_candidates[0]
lines.insert(qidx, case_entry)

new_text = "".join(lines)
v2.write_text(new_text)
print("V2 menu updated with separate V3 UFS test action.")
PY

bash -n "$V2"

echo
echo "V3 CREATED: $V3"
echo "V2 BACKUP:  $BACKUP"
echo "V2 UPDATED: $V2"
echo
echo "New menu option: [10] UFS repository tests"
echo "V3 syntax check: PASS"
echo "V2 syntax check: PASS"
echo "No repository source files were changed."
echo "No device operations were performed."
