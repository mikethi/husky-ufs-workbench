#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

WORKSPACE="$HOME/husky-ufs-online-20261210T081133Z"
UBOOT="$WORKSPACE/sources/uboot"
LINUX="$WORKSPACE/sources/linux-omamobile"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT="$WORKSPACE/evidence/gs301-ufs-implementation-map-$UTC.txt"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$WORKSPACE/evidence"
exec > >(tee -a "$REPORT") 2>&1

section() {
    printf '\n\n========== %s ==========\n' "$1"
}

repo_state() {
    local label="$1" dir="$2" expected="$3"
    section "$label SOURCE STATE"

    if [[ ! -d "$dir/.git" ]]; then
        echo "ERROR: Git checkout missing: $dir"
        return 0
    fi

    echo "PATH: $dir"
    echo "HEAD: $(git -C "$dir" rev-parse HEAD)"
    echo "EXPECTED: $expected"
    echo "BRANCH: $(git -C "$dir" branch --show-current)"
    echo "STATUS:"
    git -C "$dir" status --short
    echo "SUBMODULE STATUS:"
    git -C "$dir" submodule status || true

    if [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]]; then
        echo "REVISION CHECK: MATCH"
    else
        echo "REVISION CHECK: DIFFERENT FROM RECORDED MANIFEST"
    fi
}

echo "GS301 / HUSKY UFS IMPLEMENTATION SOURCE MAP"
echo "UTC: $(date -u +%FT%TZ)"
echo "POLICY: READ ONLY"
echo "No source edits, checkout, fetch, reset, build, device access, staging, commit or push."

repo_state "U-BOOT" "$UBOOT" \
    "ddb50d58ee013903c11cb9a8f066cfe0b845b842"

repo_state "LINUX OMAMOBILE" "$LINUX" \
    "d51b3a8692c303d2e0f60831050d0ae3fc6fecbe"

section "U-BOOT UFS FRAMEWORK FILES"

for f in \
    drivers/ufs/ufs.h \
    drivers/ufs/ufs-uclass.c \
    drivers/ufs/Kconfig \
    drivers/ufs/Makefile \
    drivers/ufs/ufs-qcom.c \
    drivers/ufs/ufs-mediatek.c \
    drivers/ufs/ufs-renesas.c \
    drivers/ufs/ufs-rockchip.c \
    drivers/ufs/ufs-amd-versal2.c
do
    if [[ -f "$UBOOT/$f" ]]; then
        echo
        echo "----- $f -----"
        case "$f" in
            drivers/ufs/ufs.h)
                grep -nE \
                  'struct ufs_hba|struct ufs_hba_variant_ops|struct ufs_host|phy_initialization|device_reset|setup_clocks|hce_enable|link_startup|power_change|hba_enable|ufshcd_' \
                  "$UBOOT/$f" || true
                ;;
            drivers/ufs/ufs-uclass.c)
                grep -nE \
                  'U_BOOT_DRIVER|UCLASS_UFS|ufshcd_probe|ufshcd_init|ufshcd_link_startup|ufshcd_host|ops_|reset|clock|regulator|phy' \
                  "$UBOOT/$f" || true
                ;;
            *)
                grep -nE \
                  'U_BOOT_DRIVER|UCLASS_DRIVER|UFS_|compatible|of_match|probe|bind|priv_auto|plat_auto|clk|reset|regulator|phy|syscon|readl|writel|udelay|mdelay|ops|hba' \
                  "$UBOOT/$f" || true
                ;;
        esac
    fi
done

section "U-BOOT DRIVER REGISTRATION AND API REFERENCES"

grep -RInE \
  --include='*.c' --include='*.h' --include='Kconfig' --include='Makefile' \
  --exclude-dir=.git \
  'struct ufs_hba_variant_ops|UCLASS_UFS|UFS_HOST|ufshcd_link_startup|phy_initialization|device_reset' \
  "$UBOOT/drivers/ufs" "$UBOOT/include" \
  > "$TMP/uboot-api.txt" || true
sed -n '1,260p' "$TMP/uboot-api.txt"

section "LINUX UFS AND EXYNOS DRIVER CANDIDATES"

find "$LINUX/drivers" -type f \
  \( -iname '*ufs*' -o -iname '*unipro*' -o -iname '*phy*exynos*' \) \
  -not -path '*/.git/*' -print | sort

grep -RInE \
  --include='*.c' --include='*.h' \
  --exclude-dir=.git \
  'gs301|zuma|exynos.*ufs|ufs.*exynos|samsung,exynos-ufs|UFS_EMBD|GATE_UFS_EMBD|ufshcd|unipro|hibern8|lane.*gear|gear.*lane' \
  "$LINUX/drivers/ufs" "$LINUX/drivers/phy" \
  > "$TMP/linux-ufs-hits.txt" || true
echo "Linux driver search hits:"
sed -n '1,320p' "$TMP/linux-ufs-hits.txt"

section "LINUX DEVICE TREE CANDIDATES"

find "$LINUX/arch/arm64/boot/dts" -type f \
  \( -iname '*zuma*' -o -iname '*husky*' -o -iname '*gs301*' \) \
  -print | sort

grep -RInE \
  --include='*.dts' --include='*.dtsi' \
  --exclude-dir=.git \
  'ufs@13200000|13200000|samsung,exynos-ufs|UFS_EMBD|GATE_UFS_EMBD|ufs_phy|ufs-phy|hs-i2c|hs-ufs|unipro|phy.*ufs|ufs.*phy|vcc.*ufs|vdd.*ufs|ufs.*reset|reset.*ufs' \
  "$LINUX/arch/arm64/boot/dts" \
  > "$TMP/linux-dt-hits.txt" || true
echo "Device-tree search hits:"
sed -n '1,360p' "$TMP/linux-dt-hits.txt"

section "LINUX CLOCK, RESET, REGULATOR AND SYSREG DEFINITIONS"

grep -RInE \
  --include='*.c' --include='*.h' --include='*.yaml' --include='*.txt' \
  --exclude-dir=.git \
  'GATE_UFS_EMBD|UFS_EMBD|ufs.*reset|reset.*ufs|ufs.*isolation|UFS.*IOCC|UFS.*PHY|13280000|132a0000|13204000|13020000|13060000' \
  "$LINUX/drivers/clk" "$LINUX/drivers/reset" \
  "$LINUX/drivers/regulator" "$LINUX/include/dt-bindings" \
  "$LINUX/drivers/phy" \
  > "$TMP/linux-resource-hits.txt" || true
sed -n '1,320p' "$TMP/linux-resource-hits.txt"

section "U-BOOT DEVICE TREE BINDINGS AND EXISTING EXYNOS SUPPORT"

grep -RInE \
  --include='*.c' --include='*.h' --include='*.yaml' --include='*.dts' --include='*.dtsi' \
  --exclude-dir=.git \
  'exynos.*ufs|ufs.*exynos|samsung,exynos-ufs|GS301|Zuma|ufs@' \
  "$UBOOT/drivers" "$UBOOT/dts" "$UBOOT/include" \
  > "$TMP/uboot-exynos-hits.txt" || true
sed -n '1,240p' "$TMP/uboot-exynos-hits.txt"

section "REFERENCE BUILD AND PRESERVED ARTIFACT"

ARTIFACT="$WORKSPACE/artifacts/sandbox-build-20261210T102331Z/u-boot"
if [[ -f "$ARTIFACT" ]]; then
    sha256sum "$ARTIFACT"
    file "$ARTIFACT"
else
    echo "Preserved sandbox artifact not found at expected path."
fi

section "SUMMARY AND IMPLEMENTATION GUARDRAILS"
cat <<'EOF'
1. Do not copy Linux driver code into U-Boot without adapting APIs.
2. Identify exact register sequences and their source revision before implementation.
3. Separate controller, PHY, clock, reset, regulator and sysreg dependencies.
4. Do not infer undocumented register values from names or nearby offsets.
5. Keep hardware initialization disabled until the sequence is reviewed.
6. First implementation milestone is compile-only and sandbox validation.
7. No physical UFS writes, boot-LU changes, flashing or rebooting.
8. Preserve all existing dirty source work.
EOF

section "REPORT COMPLETE"
echo "REPORT: $REPORT"
echo "TEMPORARY SEARCH FILES REMOVED ON EXIT"
echo "No source files were modified."
