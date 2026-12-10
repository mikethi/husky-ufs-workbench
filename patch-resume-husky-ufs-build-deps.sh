#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

SCRIPT="$HOME/resume-husky-ufs-online-build.sh"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP="${SCRIPT}.before-efitools-${UTC}"

[[ -f "$SCRIPT" ]] || {
    echo "ERROR: Script not found: $SCRIPT" >&2
    exit 1
}

cp -a "$SCRIPT" "$BACKUP"

# Add the EFI signature-list utilities package.
if ! grep -Eq '^PACKAGES=.*(^|[[:space:]])efitools([[:space:]]|$)' "$SCRIPT"; then
    sed -i '/^PACKAGES=(/s/^PACKAGES=(/PACKAGES=(efitools /' "$SCRIPT"
fi

# Enable verbose Make output on the actual sandbox build command.
if grep -Fq 'V=1 -j"$JOBS"' "$SCRIPT"; then
    echo "Verbose Make output already enabled."
elif grep -Fq 'make -C "$UBOOT" O="$OUT" -j"$JOBS" 2>&1 | tee "$BUILD_LOG"' "$SCRIPT"; then
    sed -i '/make -C "\$UBOOT" O="\$OUT" -j"\$JOBS"/s/-j"\$JOBS"/V=1 -j"$JOBS"/' "$SCRIPT"
else
    echo "ERROR: Expected sandbox build command not found." >&2
    exit 2
fi

bash -n "$SCRIPT"

echo "===== DEPENDENCIES ====="
grep -n '^PACKAGES=' "$SCRIPT"

echo "===== BUILD COMMAND ====="
grep -n 'make -C.*BUILD_LOG' "$SCRIPT"

echo "===== PATCH RESULT ====="
echo "Backup: $BACKUP"
echo "Syntax: PASS"
