#!/usr/bin/env bash
# ==============================================================================
# Static CI Gate for Linksys-MR7500-OpenWrt-NSS
# Checks: no tracked binaries, no secrets/local URIs, zero qosmio URLs,
# DTS guardrails (mainline + NSS), AQR114C watchdog guardrails, NSS 12.5
# patch stack, REA docs, mkmbn_elf.py self-test, and patch apply checks.
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

check() {
    local name="$1"; shift
    if "$@"; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name"
        FAIL=$((FAIL + 1))
    fi
}

echo "=== Linksys-MR7500-OpenWrt-NSS Static CI ==="

# 1. Zero binary blobs or build artifacts in repo (ignoring .git)
check "no binary blobs in repository" bash -c "
    ! find '$REPO_ROOT' -not -path '*/.git*' -type f | grep -iE '\\.(bin|cld|itb|img|elf|mbn|ko|o|ubi)$'
"

# 2. No local Windows file:// URIs or obvious tokens
check "no local file:// URIs" bash -c "
    ! grep -rnE 'file:///[A-Za-z]:/' '$REPO_ROOT/openwrt' '$REPO_ROOT/uboot' '$REPO_ROOT/scripts' '$REPO_ROOT/docs/rea' '$REPO_ROOT/README.md' 2>/dev/null
"
check "no hardcoded GitHub PATs" bash -c "
    ! grep -rnE 'gh[pousr]_[A-Za-z0-9]{20,}' '$REPO_ROOT' --exclude-dir=.git 2>/dev/null
"

# 3. Zero qosmio URLs in self-hosted NSS feed and OpenWrt build scripts
check "zero qosmio URLs in openwrt/feeds/mr7500-nss and openwrt/scripts" bash -c "
    ! grep -rnIE 'https?://[^[:space:]]*qosmio|github\.com/qosmio' '$REPO_ROOT/openwrt/feeds/mr7500-nss' '$REPO_ROOT/openwrt/scripts' 2>/dev/null
"

# 4. MR7500 DTS guardrails (mainline 0001 + NSS DTS)
P1="$REPO_ROOT/openwrt/patches/0001-qualcommax-mr7500-fix-dts-psgmii-aqr-bt-leds.patch"
NSS_DTS="$REPO_ROOT/openwrt/dts-nss/ipq6018-mr7500.dts"
check "0001 patch exists" test -f "$P1"
check "0001 switches to psgmii (no added qsgmii)" bash -c "! grep -E '^\\+.*\"qsgmii\"' '$P1'"
check "0001 drops aqr_fw nvmem-cells (no added aqr_fw)" bash -c "! grep -E '^\\+.*aqr_fw' '$P1'"
check "0001 fixes green:wan LED" grep -qE '^\+.*90000\.mdio-1:08:green:wan' "$P1"
check "0001 adds bt-reset GPIO 34 hog" grep -qE '^\+.*bt-reset' "$P1"

check "NSS DTS exists" test -f "$NSS_DTS"
check "NSS DTS uses psgmii (zero qsgmii)" bash -c "grep -q 'qcom,package-mode = \"psgmii\"' '$NSS_DTS' && ! grep -q '\"qsgmii\"' '$NSS_DTS'"
check "NSS DTS omits aqr_fw nvmem-cells" bash -c "! grep -q 'aqr_fw' '$NSS_DTS'"
check "NSS DTS has bt-reset GPIO 34 hog" grep -q 'line-name = "bt-reset"' "$NSS_DTS"
check "NSS DTS has max-speed = <5000>" grep -q 'max-speed = <5000>;' "$NSS_DTS"
check "NSS DTS has NO nss_macsec0" bash -c "! grep -q 'nss_macsec0' '$NSS_DTS'"

# 5. Watchdog + deferred rootfs FW load patch guardrails
P3="$REPO_ROOT/openwrt/patches/0003-qualcommax-mr7500-add-aqr114c-fw-watchdog-and-led-stretch.patch"
check "0003 patch exists" test -f "$P3"
check "0003 has no AQR_FW_RELOAD_MAX_FAILS cap" bash -c "! grep -q 'AQR_FW_RELOAD_MAX_FAILS' '$P3'"
check "0003 includes phy_device_reset fallback" grep -q 'phy_device_reset' "$P3"
check "0003 fixes ACT_STRETCH GENMASK(1, 0)" grep -q 'GENMASK(1, 0)' "$P3"
check "0003 uses request_firmware_direct" grep -q 'request_firmware_direct' "$P3"
check "0003 handles fw_deferred" grep -q 'fw_deferred' "$P3"

# 6. NSS 12.5 trimmed kernel patch stack (all 11 non-empty)
check "openwrt/patches-nss has 11 non-empty patches" bash -c "
    count=\$(find '$REPO_ROOT/openwrt/patches-nss' -maxdepth 1 -name '*.patch' -type f -size +0c | wc -l)
    [ \"\$count\" -eq 11 ]
"

# 7. Persisted NSS kernel config fragment
check "openwrt/config/ipq60xx_nss_kernel_config_fragment exists" test -f "$REPO_ROOT/openwrt/config/ipq60xx_nss_kernel_config_fragment"

# 8. Overlay safety: no nss_offload param in openwrt/files
check "openwrt/files has no nss_offload module param file" bash -c "test ! -f '$REPO_ROOT/openwrt/files/etc/modules.d/ath11k'"

# 9. REA reports present
for doc in NSS_12_5_ARCHITECTURE_AND_TUNING.md UBOOT_AND_BOOTCHAIN_ANALYSIS.md UBOOT_GAP_ANALYSIS_AND_OPTIMIZATION.md; do
    check "docs/rea/$doc present" test -s "$REPO_ROOT/docs/rea/$doc"
done

# 10. U-Boot MBN wrapper self-test
check "uboot mkmbn_elf.py self-test" python3 "$REPO_ROOT/uboot/scripts/mkmbn_elf.py" --self-test

# 11. Patch apply checks (if upstream trees exist locally)
if [ -d "$HOME/openwrt-mr7500-upstream/.git" ]; then
    check "openwrt patches clean (mainline or NSS-DTS-superseded) against upstream tree" bash -c "
        cd '$HOME/openwrt-mr7500-upstream'
        if git apply --check '$REPO_ROOT'/openwrt/patches/0001-*.patch 2>/dev/null; then
            for p in '$REPO_ROOT'/openwrt/patches/*.patch; do git apply --check \"\$p\"; done
        else
            for p in \$(ls '$REPO_ROOT'/openwrt/patches/*.patch | tac); do
                if [[ \"\$(basename \"\$p\")\" == 0001-* ]] && grep -q 'ipq6018-nss.dtsi' target/linux/qualcommax/dts/ipq6018-mr7500.dts 2>/dev/null; then
                    continue
                fi
                git apply --reverse --check \"\$p\"
            done
        fi
    "
fi

if [ -d "$HOME/u-boot-mr7500/.git" ]; then
    check "uboot patches match upstream v2026.10 pin" bash -c "
        cd '$HOME/u-boot-mr7500'
        git apply --reverse --check '$REPO_ROOT'/uboot/patches/*.patch
    "
fi

echo "=== CI Summary: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
