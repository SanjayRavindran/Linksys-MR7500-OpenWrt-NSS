#!/usr/bin/env bash
# ==============================================================================
# Static CI Gate for Linksys-MR7500-OpenWrt-NSS
# Checks: no tracked binaries, no secrets/local URIs, DTS guardrails,
# patch syntax / apply checks, and mkmbn_elf.py self-test.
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
    ! find '$REPO_ROOT' -not -path '*/.git*' -type f | grep -iE '\.(bin|cld|itb|img|elf|mbn|ko|o|ubi)$'
"

# 2. No local Windows file:// URIs or obvious tokens
check "no local file:// URIs" bash -c "
    ! grep -rnE 'file:///[A-Za-z]:/' '$REPO_ROOT/openwrt' '$REPO_ROOT/uboot' '$REPO_ROOT/scripts' '$REPO_ROOT/README.md' 2>/dev/null
"
check "no hardcoded GitHub PATs" bash -c "
    ! grep -rnE 'gh[pousr]_[A-Za-z0-9]{20,}' '$REPO_ROOT' --exclude-dir=.git 2>/dev/null
"

# 3. MR7500 DTS guardrails in openwrt/patches/0001*
P1="$REPO_ROOT/openwrt/patches/0001-qualcommax-mr7500-fix-dts-psgmii-aqr-bt-leds.patch"
check "0001 patch exists" test -f "$P1"
check "0001 switches to psgmii (no added qsgmii)" bash -c "! grep -E '^\+.*\"qsgmii\"' '$P1'"
check "0001 drops aqr_fw nvmem-cells (no added aqr_fw)" bash -c "! grep -E '^\+.*aqr_fw' '$P1'"
check "0001 fixes green:wan LED" grep -qE '^\+.*90000\.mdio-1:08:green:wan' "$P1"
check "0001 adds bt-reset GPIO 34 hog" grep -qE '^\+.*bt-reset' "$P1"

# 4. Watchdog patch guardrails (no permanent retry cap)
P3="$REPO_ROOT/openwrt/patches/0003-qualcommax-mr7500-add-aqr114c-fw-watchdog-and-led-stretch.patch"
check "0003 patch exists" test -f "$P3"
check "0003 has no AQR_FW_RELOAD_MAX_FAILS cap" bash -c "! grep -q 'AQR_FW_RELOAD_MAX_FAILS' '$P3'"
check "0003 includes phy_device_reset fallback" grep -q 'phy_device_reset' "$P3"
check "0003 fixes ACT_STRETCH GENMASK(1, 0)" grep -q 'GENMASK(1, 0)' "$P3"

# 5. Overlay safety: no nss_offload param in openwrt/files
check "openwrt/files has no nss_offload module param file" bash -c "test ! -f '$REPO_ROOT/openwrt/files/etc/modules.d/ath11k'"

# 6. U-Boot MBN wrapper self-test
check "uboot mkmbn_elf.py self-test" python3 "$REPO_ROOT/uboot/scripts/mkmbn_elf.py" --self-test

# 7. Patch apply checks (if upstream trees exist locally)
if [ -d "$HOME/openwrt-mr7500-upstream/.git" ]; then
    check "openwrt patches clean (forward or reverse) against upstream tree" bash -c "
        cd '$HOME/openwrt-mr7500-upstream'
        if git apply --check '$REPO_ROOT'/openwrt/patches/0001-*.patch 2>/dev/null; then
            for p in '$REPO_ROOT'/openwrt/patches/*.patch; do git apply --check \"\$p\"; done
        else
            for p in \$(ls '$REPO_ROOT'/openwrt/patches/*.patch | tac); do git apply --reverse --check \"\$p\"; done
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
