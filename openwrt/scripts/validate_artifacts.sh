#!/usr/bin/env bash
# ==============================================================================
# Mandatory Binary Verification Gates for Linksys MR7500 Upstream OpenWrt 6.18
# Checks sysupgrade.bin (FIT kernel + DTB + squashfs) and module/kernel symbols.
# Usage: validate_artifacts.sh <profile_out_dir> <router|switch-ap> <build_dir> [nss|mainline]
# ==============================================================================
set -euo pipefail

OUT_DIR="${1:?Usage: $0 <profile_out_dir> <router|switch-ap> <build_dir> [nss|mainline]}"
PROFILE="${2:?Missing profile (router|switch-ap)}"
BUILD_DIR="${3:?Missing openwrt build_dir}"
MODE="${4:-auto}"
EXPECTED_AQR_SHA="32bc96c20351d7981d2d905b843899834e6dd620844218d6f3e1ecb9691745f3"
EXPECTED_NSS_SHA="3c7708960681859a24d964895dff166f2336de8ccaae4ba9e7e39f272561ccee"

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

SYSUP="$(ls "$OUT_DIR"/*linksys_mr7500*squashfs-sysupgrade.bin 2>/dev/null | head -n 1 || true)"
if [ -z "$SYSUP" ] || [ ! -f "$SYSUP" ]; then
    echo "[-] sysupgrade.bin not found in $OUT_DIR"
    exit 1
fi
echo "=== Validating $PROFILE artifact ($MODE): $SYSUP ($(stat -c%s "$SYSUP") B) ==="
echo "    SHA-256: $(sha256sum "$SYSUP" | awk '{print $1}')"

TMP="$(mktemp -d /tmp/mr7500_val_XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

# Extract sysupgrade tar contents
tar -xf "$SYSUP" -C "$TMP"
ROOTFS="$(find "$TMP" -name 'root' -type f | head -n 1)"
KERNEL="$(find "$TMP" -name 'kernel' -type f | head -n 1)"
check "sysupgrade tar contains kernel and root" test -n "$ROOTFS" -a -n "$KERNEL"
if [ -n "$KERNEL" ]; then
    KSZ="$(stat -c%s "$KERNEL")"
    check "FIT kernel size ($KSZ B) < 8 MiB" test "$KSZ" -lt 8388608
fi

# 1. Extract & verify SquashFS rootfs (non-root safe)
unsquashfs -no-progress -d "$TMP/sq" "$ROOTFS" >/dev/null 2>&1 || test -d "$TMP/sq/etc"

if [ "$MODE" = "auto" ]; then
    if find "$TMP/sq/lib/modules" -name 'qca-nss-drv.ko' -type f 2>/dev/null | grep -q .; then
        MODE="nss"
    else
        MODE="mainline"
    fi
fi
echo "    Detected/selected mode: $MODE"

AQR_FILE="$TMP/sq/lib/firmware/marvell/AQR114C.cld"
check "AQR114C.cld present in rootfs" test -f "$AQR_FILE"
check "AQR114C.cld SHA-256 matches v5.6.5 Divo" bash -c "[ \"\$(sha256sum '$AQR_FILE' | awk '{print \$1}')\" = '$EXPECTED_AQR_SHA' ]"
check "01_leds has green:wan (not green:lan)" grep -q '90000.mdio-1:08:green:wan' "$TMP/sq/etc/board.d/01_leds"
check "01_leds has no link_10 on mr7500 wan" bash -c "! awk '/^linksys,mr7500\\)/,/;;/' '$TMP/sq/etc/board.d/01_leds' | grep 'wan-port-' | grep -q 'link_10 '"
check "no nss_offload module param in /etc/modules.d/ath11k" bash -c "! grep -qs 'nss_offload' '$TMP/sq/etc/modules.d/ath11k' 2>/dev/null"
check "mr7500-irq-tune present and executable" test -x "$TMP/sq/etc/init.d/mr7500-irq-tune"
check "mr7500-persist-log present and executable" test -x "$TMP/sq/etc/init.d/mr7500-persist-log"
check "mr7500-log-watch present and executable" test -x "$TMP/sq/usr/sbin/mr7500-log-watch"
check "10-wan-aqr hotplug present" test -f "$TMP/sq/etc/hotplug.d/iface/10-wan-aqr"

if [ "$PROFILE" = "switch-ap" ]; then
    check "switch-ap config has 192.168.1.91" grep -q '192.168.1.91' "$TMP/sq/etc/config/network"
    check "switch-ap bridges wan in br-lan" grep -q "list ports 'wan'" "$TMP/sq/etc/config/network"
    check "switch-ap disables lan DHCP" grep -q "option ignore '1'" "$TMP/sq/etc/config/dhcp"
else
    check "router profile has 99-mr7500-defaults" test -x "$TMP/sq/etc/uci-defaults/99-mr7500-defaults"
    check "router profile sets 10.143.1.1 default" grep -q '10.143.1.1' "$TMP/sq/etc/uci-defaults/99-mr7500-defaults"
fi

# 1b. NSS 12.5 Firmware + Kernel Module Gates
if [ "$MODE" = "nss" ]; then
    NSS_FILE="$TMP/sq/lib/firmware/qca-nss0-retail.bin"
    check "qca-nss0-retail.bin present in rootfs" test -f "$NSS_FILE"
    check "qca-nss0-retail.bin SHA-256 matches 12.5-210-CP.R" bash -c "[ \"\$(sha256sum '$NSS_FILE' | awk '{print \$1}')\" = '$EXPECTED_NSS_SHA' ]"
    check "qca-nss0.bin symlink points to qca-nss0-retail.bin" bash -c "[ \"\$(readlink '$TMP/sq/lib/firmware/qca-nss0.bin')\" = 'qca-nss0-retail.bin' ]"
    for fw in ifpp.bin ipue.bin ofpp.bin opue.bin; do
        check "EIP-197 microcode /lib/firmware/$fw present" test -f "$TMP/sq/lib/firmware/$fw"
    done
    for mod in qca-ssdk.ko qca-nss-dp.ko qca-nss-drv.ko ecm.ko qca-nss-bridge-mgr.ko qca-nss-vlan.ko qca-nss-pppoe.ko qca-nss-qdisc.ko qca-nss-crypto.ko aquantia.ko ath11k_ahb.ko; do
        check "module $mod present in rootfs" bash -c "find '$TMP/sq/lib/modules' -name '$mod' -type f | grep -q ."
    done
    SSDK_KO="$(find "$TMP/sq/lib/modules" -name 'qca-ssdk.ko' -type f | head -n 1 || true)"
    if [ -n "$SSDK_KO" ]; then
        check "qca-ssdk.ko has Patch 003 AQR deferral" bash -c "strings '$SSDK_KO' | grep -q 'deferring hw init to Linux PHY driver'"
    fi
fi

# 2. Verify compiled MR7500 DTB
DTB="$(find "$BUILD_DIR"/build_dir/target-*/linux-qualcommax_ipq60xx/ -name '*ipq6018-mr7500*.dtb' -type f | head -n 1 || true)"
check "compiled ipq6018-mr7500.dtb exists" test -n "$DTB"
if [ -n "$DTB" ]; then
    dtc -q -I dtb -O dts -o "$TMP/mr7500.dts" "$DTB"
    check "DTB uses qcom,package-mode = psgmii" grep -q 'qcom,package-mode = "psgmii"' "$TMP/mr7500.dts"
    check "DTB has ZERO qsgmii references" bash -c "! grep -q '\"qsgmii\"' '$TMP/mr7500.dts'"
    check "DTB has 4 enabled psgmii dp entries" python3 -c "
import re, sys
s = open('$TMP/mr7500.dts').read()
blocks = re.findall(r'\tdp[1-5]\s*\{(.*?)\n\t\t\};', s, re.S)
enabled = [b for b in blocks if 'phy-mode = \"psgmii\"' in b and 'status = \"okay\"' in b]
sys.exit(0 if len(enabled) == 4 else 1)
"
    check "DTB has usxgmii in-band-status on wan" grep -q 'managed = "in-band-status"' "$TMP/mr7500.dts"
    check "DTB has max-speed = 5000 (0x1388) on wan" grep -q 'max-speed = <0x1388>' "$TMP/mr7500.dts"
    check "DTB omits nvmem-cells on ethernet-phy@8" python3 -c "
import re, sys
s = open('$TMP/mr7500.dts').read()
m = re.search(r'ethernet-phy@8\s*\{(.*?)\n\s*leds\s*\{', s, re.S)
sys.exit(0 if m and 'nvmem-cells' not in m.group(1) and 'aqr_fw' not in m.group(1) else 1)
"
    check "DTB holds bt-reset GPIO 34 hog" grep -q 'line-name = "bt-reset"' "$TMP/mr7500.dts"
    check "DTB has blsp1_uart2 disabled" python3 -c "
import re, sys
s = open('$TMP/mr7500.dts').read()
m = re.search(r'serial@78b0000\s*\{(.*?)\};', s, re.S)
sys.exit(0 if m and 'status = \"disabled\"' in m.group(1) else 1)
"
    check "DTB enables apc_cpr (power-controller@b018000 status = okay)" python3 -c "
import re, sys
s = open('$TMP/mr7500.dts').read()
m = re.search(r'power-controller@b018000\s*\{(.*?)\n\t\t\};', s, re.S)
sys.exit(0 if m and 'status = \"okay\"' in m.group(1) else 1)
"
    if [ "$MODE" = "nss" ]; then
        check "DTB has NO nss_macsec0" bash -c "! grep -q 'nss_macsec0' '$TMP/mr7500.dts'"
        check "DTB q6_region is 0x3700000 (no ramoops overlap)" python3 -c "
import re, sys
s = open('$TMP/mr7500.dts').read()
m = re.search(r'memory@4ab00000\s*\{(.*?)\};', s, re.S)
sys.exit(0 if m and '0x3700000' in m.group(1) and '0x5500000' not in m.group(1) else 1)
"
        check "module ramoops.ko present in rootfs" test -n "$(find "$TMP/sq/lib/modules" -name 'ramoops.ko' -type f 2>/dev/null | head -n 1)"
    fi
fi

# 3. Verify Aquantia symbols (aquantia.ko or built-in vmlinux)
VMLINUX="$(find "$BUILD_DIR"/build_dir/target-*/linux-qualcommax_ipq60xx/linux-*/ -maxdepth 1 -name 'vmlinux' -type f | head -n 1 || true)"
AQR_KO="$(find "$TMP/sq/lib/modules" -name 'aquantia.ko' -type f 2>/dev/null | head -n 1 || true)"
NM_BIN="$(find "$BUILD_DIR"/staging_dir/toolchain-*/bin/ -name 'aarch64-openwrt-linux*-nm' | head -n 1 || echo nm)"
SYM_TARGET="${AQR_KO:-$VMLINUX}"
check "Aquantia symbol target exists" test -n "$SYM_TARGET" -a -f "$SYM_TARGET"
if [ -n "$SYM_TARGET" ] && [ -f "$SYM_TARGET" ]; then
    "$NM_BIN" "$SYM_TARGET" > "$TMP/aqr.syms"
    check "aquantia has request_firmware_direct" grep -q 'request_firmware_direct' "$TMP/aqr.syms"
    check "aquantia has aqr107_fw_reload_work" grep -q 'aqr107_fw_reload_work' "$TMP/aqr.syms"
    check "aquantia has deferred rootfs FW load (Loading deferred AQR firmware)" bash -c "strings '$SYM_TARGET' | grep -q 'Loading deferred AQR firmware'"
    check "aquantia has aqr_phy_led_restore" grep -q 'aqr_phy_led_restore' "$TMP/aqr.syms"
    check "aquantia has aqr_firmware_reload" grep -q 'aqr_firmware_reload' "$TMP/aqr.syms"
    check "aquantia has aqr107_remove" grep -q 'aqr107_remove' "$TMP/aqr.syms"
    check "aquantia has NO AQR_FW_RELOAD_MAX_FAILS string" bash -c "! strings '$SYM_TARGET' | grep -q 'max consecutive fails'"
    check "aquantia has GPIO hard reset fallback (string + mdio_device_reset)" bash -c "strings '$SYM_TARGET' | grep -q 'AQR asserting hardware reset GPIO' && grep -q 'mdio_device_reset' '$TMP/aqr.syms'"
fi

# 4. Verify ath11k_ahb.ko contains ce_irq_lock / ath11k_ahb_ce_irq_set
ATH_KO="$(find "$TMP/sq/lib/modules" -name 'ath11k_ahb.ko' -type f 2>/dev/null | head -n 1 || true)"
ATH_OBJ="$(find "$BUILD_DIR"/build_dir/target-*/linux-qualcommax_ipq60xx/ -path '*ath11k*' -name 'ahb.o' -type f 2>/dev/null | head -n 1 || true)"
check "ath11k_ahb.ko present in rootfs" test -n "$ATH_KO"
if [ -n "$ATH_OBJ" ]; then
    check "ath11k_ahb ahb.o contains ath11k_ahb_ce_irq_set" bash -c "'$NM_BIN' '$ATH_OBJ' | grep -q 'ath11k_ahb_ce_irq_set'"
fi

echo "=== Summary ($MODE / $PROFILE): $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
