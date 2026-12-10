#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# Husky UFS online-source resume/build workflow.
# Existing repositories are reused without fetch, reset, checkout, or reclone.
# Build output is isolated under the workspace build directory.
# No commits, pushes, uploads, flashing, or device writes.

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
UTC="$(date -u +%Y%m%dT%H%M%SZ)"
SCRIPT="$HOME/resume-husky-ufs-online-build.sh"

log() {
    printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

# Reuse an explicitly supplied workspace, otherwise choose the newest
# existing Husky UFS workspace containing the U-Boot repository.
if [[ -n "${HUSKY_UFS_ROOT:-}" ]]; then
    ROOT="$HUSKY_UFS_ROOT"
    [[ -d "$ROOT" ]] || {
        echo "ERROR: HUSKY_UFS_ROOT does not exist: $ROOT" >&2
        exit 2
    }
else
    ROOT=""
    while IFS= read -r candidate; do
        if [[ -d "$candidate/sources/uboot/.git" ]]; then
            ROOT="$candidate"
            break
        fi
    done < <(ls -1dt "$HOME"/husky-ufs-online-* 2>/dev/null || true)

    if [[ -z "$ROOT" ]]; then
        ROOT="$HOME/husky-ufs-online-$UTC"
    fi
fi

SOURCES="$ROOT/sources"
BUILD="$ROOT/build"
EVIDENCE="$ROOT/evidence"
OUT="$BUILD/sandbox"

mkdir -p "$SOURCES" "$BUILD" "$EVIDENCE"

LOG="$ROOT/husky-ufs-resume-$UTC.txt"
BUILD_LOG="$EVIDENCE/uboot-sandbox-build-$UTC.txt"
MANIFEST="$EVIDENCE/resume-manifest-$UTC.txt"

# Capture all terminal output in a timestamped execution log.
exec > >(tee -a "$LOG") 2>&1
set -x

trap 'rc=$?; set +x; log "EXIT status=$rc"; log "Execution log: $LOG"; exit "$rc"' EXIT

log "HUSKY UFS RESUME / BUILD"
log "Workspace: $ROOT"
log "Sources:   $SOURCES"
log "Build:     $OUT"
log "Evidence:  $EVIDENCE"
log "Policy: reuse existing repositories; clone only missing repositories."
log "Policy: no source commits, pushes, uploads, flashing, or device writes."

# Repository directory names and canonical public remotes.
declare -A REPOS=(
    [uboot]="https://github.com/u-boot/u-boot.git"
    [pmos-husky]="https://github.com/mikethi/pmos-husky.git"
    [linux-omamobile]="https://github.com/mikethi/linux-omamobile.git"
    [omamobile]="https://github.com/derekross/omamobile.git"
    [pixel-boot-control]="https://github.com/Trijal08/pixel-boot-control.git"
)

normalize_url() {
    local value="$1"
    value="${value%.git}"
    value="${value%/}"
    printf '%s' "$value"
}

log "===== REPOSITORY REUSE / MISSING-ONLY CLONE CHECK ====="

for name in uboot pmos-husky linux-omamobile omamobile pixel-boot-control; do
    url="${REPOS[$name]}"
    dir="$SOURCES/$name"

    if [[ -d "$dir/.git" ]]; then
        actual="$(git -C "$dir" remote get-url origin)"
        if [[ "$(normalize_url "$actual")" != "$(normalize_url "$url")" ]]; then
            log "ERROR: Existing $name repository has an unexpected origin."
            log "Expected: $url"
            log "Actual:   $actual"
            log "Stopping without modifying or replacing it."
            exit 3
        fi

        log "REUSE: $name"
        log "Origin: $actual"
        log "HEAD:   $(git -C "$dir" rev-parse HEAD)"
        log "No fetch or download performed."
    elif [[ -e "$dir" ]]; then
        log "ERROR: $dir exists but is not a Git working repository."
        log "Refusing to overwrite or delete it."
        exit 4
    else
        log "MISSING: $name"
        log "Cloning only this missing repository."
        git clone --depth 1 "$url" "$dir"
        log "Cloned HEAD: $(git -C "$dir" rev-parse HEAD)"
    fi
done

UBOOT="$SOURCES/uboot"
[[ -f "$UBOOT/Makefile" ]] || {
    log "ERROR: U-Boot Makefile not found."
    exit 5
}

log "===== HOST DEPENDENCY CHECK ====="

PY_MM="$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
PY_DEV_PACKAGE="python${PY_MM}-dev"
PY_INCLUDE="$(python3 -c 'import sysconfig; print(sysconfig.get_path("include"))')"
PY_HEADER="$PY_INCLUDE/Python.h"

log "Python: $(python3 --version)"
log "Python include directory: $PY_INCLUDE"
log "Matching development package: $PY_DEV_PACKAGE"

PACKAGES=(efitools device-tree-compiler uuid-dev libgnutls28-dev pkg-config python3-packaging python3-pycryptodome python3-venv 
    build-essential
    bc
    bison
    flex
    libssl-dev
    libncurses-dev
    swig
    "$PY_DEV_PACKAGE"
    python3-setuptools
    python3-yaml
    python3-jsonschema
    python3-pyelftools
)

MISSING=()
for package in "${PACKAGES[@]}"; do
    if ! dpkg-query -W -f='${Status}' "$package" 2>/dev/null |
         grep -q 'install ok installed'; then
        MISSING+=("$package")
    fi
done

if ((${#MISSING[@]})); then
    log "Missing host packages: ${MISSING[*]}"
    log "Installing only missing packages."
    sudo apt-get update
    sudo apt-get install -y "${MISSING[@]}"
else
    log "All checked host packages are installed."
fi

command -v swig
test -f "$PY_HEADER" || {
    log "ERROR: Python.h still missing: $PY_HEADER"
    log "Check that $PY_DEV_PACKAGE matches the active Python interpreter."
    exit 6
}
log "PASS: Python.h exists: $PY_HEADER"

log "===== U-BOOT CONFIGURATION CHECK ====="

mkdir -p "$OUT"

if [[ ! -f "$OUT/.config" ]]; then
    log "No existing sandbox configuration; generating sandbox_defconfig."
    make -C "$UBOOT" O="$OUT" sandbox_defconfig
fi

if ! grep -q '^CONFIG_SCSI=y$' "$OUT/.config" ||
   ! grep -q '^CONFIG_UFS=y$' "$OUT/.config"; then
    log "Enabling SCSI and UFS in the isolated sandbox output configuration."
    "$UBOOT/scripts/config" --file "$OUT/.config" \
        --enable SCSI \
        --enable UFS
    make -C "$UBOOT" O="$OUT" olddefconfig
fi

grep -E '^CONFIG_(SCSI|UFS)=' "$OUT/.config" | tee "$EVIDENCE/ufs-config-$UTC.txt"

grep -q '^CONFIG_SCSI=y$' "$OUT/.config" || {
    log "ERROR: CONFIG_SCSI is not enabled."
    exit 7
}
grep -q '^CONFIG_UFS=y$' "$OUT/.config" || {
    log "ERROR: CONFIG_UFS is not enabled."
    exit 8
}

log "PASS: CONFIG_SCSI=y and CONFIG_UFS=y"

log "===== U-BOOT SANDBOX BUILD ====="
log "Build output: $OUT"
log "Build log: $BUILD_LOG"

JOBS="${JOBS:-4}"
make -C "$UBOOT" O="$OUT" V=1 -j"$JOBS" 2>&1 | tee "$BUILD_LOG"

[[ -s "$OUT/u-boot" ]] || {
    log "ERROR: Build returned successfully but sandbox u-boot binary is absent."
    exit 9
}

log "PASS: Sandbox U-Boot binary exists."
file "$OUT/u-boot"
sha256sum "$OUT/u-boot"

log "===== REPOSITORY / BUILD MANIFEST ====="
{
    echo "UTC=$UTC"
    echo "WORKSPACE=$ROOT"
    echo "UBOOT_BUILD_OUTPUT=$OUT"
    echo "PYTHON_VERSION=$(python3 --version)"
    echo "PYTHON_HEADER=$PY_HEADER"
    echo "SWIG=$(command -v swig)"
    echo
    for name in uboot pmos-husky linux-omamobile omamobile pixel-boot-control; do
        dir="$SOURCES/$name"
        echo "[$name]"
        git -C "$dir" remote get-url origin
        git -C "$dir" rev-parse HEAD
        git -C "$dir" status --short
        echo
    done
    echo "[sandbox-config]"
    grep -E '^CONFIG_(SCSI|UFS)=' "$OUT/.config"
    echo
    echo "[sandbox-binary]"
    sha256sum "$OUT/u-boot"
} > "$MANIFEST"

log "Manifest: $MANIFEST"
log "Build log: $BUILD_LOG"
log "Execution log: $LOG"
log "RESULT: generic U-Boot sandbox build completed."

log "IMPORTANT: This is a generic framework/build check."
log "It does not establish GS301-specific driver support or physical UFS enumeration."
