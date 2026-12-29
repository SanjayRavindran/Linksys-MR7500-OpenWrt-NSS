#!/usr/bin/env bash
# ==============================================================================
# Linksys MR7500 Vanilla Upstream OpenWrt (main / Linux 6.18) Reproducible Builder
# Supports: --mode nss|mainline (default: nss)
#           --profile router|switch-ap|all (default: router)
# Zero dependency on qosmio/openwrt-ipq.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OWRT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$HOME/openwrt-mr7500-upstream}"
BASE_GIT="https://github.com/openwrt/openwrt.git"
BASE_COMMIT="$(cat "$OWRT_DIR/UPSTREAM_PIN")"
AQR_BLOB_SRC="${AQR_BLOB_SRC:-$HOME/rea-projects/aqr114c/AQR114C.cld}"
EXPECTED_AQR_SHA="32bc96c20351d7981d2d905b843899834e6dd620844218d6f3e1ecb9691745f3"
export MR7500_NSS_FW_DIR="${MR7500_NSS_FW_DIR:-$HOME/rea-projects/mr7500-blobs/nss}"
EXPECTED_NSS_SHA="3c7708960681859a24d964895dff166f2336de8ccaae4ba9e7e39f272561ccee"
BUILD_PROFILE="${BUILD_PROFILE:-router}"
BUILD_MODE="${BUILD_MODE:-nss}"
SKIP_FEED_UPDATE="${SKIP_FEED_UPDATE:-0}"
SKIP_DEFCONFIG="${SKIP_DEFCONFIG:-0}"

while [ "$#" -gt 0 ]; do
    case "$1" in
        --profile) BUILD_PROFILE="$2"; shift 2 ;;
        --mode) BUILD_MODE="$2"; shift 2 ;;
        -h|--help) echo "Usage: $0 [--mode nss|mainline] [--profile router|switch-ap|all]"; exit 0 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

case "$BUILD_PROFILE" in
    router|switch-ap|all) ;;
    *) echo "[-] Invalid profile '$BUILD_PROFILE'"; exit 1 ;;
esac

case "$BUILD_MODE" in
    nss|mainline) ;;
    *) echo "[-] Invalid mode '$BUILD_MODE'"; exit 1 ;;
esac

HOSTCC_DIR="$HOME/.local/openwrt-hostcc"
if [ -d "$HOSTCC_DIR" ]; then
    export PATH="$HOSTCC_DIR:$PATH"
fi

# 1. Verify AQR114C.cld (kept outside git)
if [ ! -f "$AQR_BLOB_SRC" ]; then
    echo "[-] Missing AQR114C.cld at $AQR_BLOB_SRC (set AQR_BLOB_SRC=/path/to/AQR114C.cld)"
    exit 1
fi
ACTUAL_SHA="$(sha256sum "$AQR_BLOB_SRC" | awk '{print $1}')"
if [ "$ACTUAL_SHA" != "$EXPECTED_AQR_SHA" ]; then
    echo "[-] AQR114C.cld SHA-256 mismatch: got $ACTUAL_SHA, expected $EXPECTED_AQR_SHA"
    exit 1
fi

# 1b. In NSS mode, verify NSS 12.5 + EIP-197 blobs (kept outside git)
if [ "$BUILD_MODE" = "nss" ]; then
    NSS_BIN="$MR7500_NSS_FW_DIR/qca-nss0-retail-12.5.bin"
    if [ ! -f "$NSS_BIN" ]; then
        echo "[-] Missing NSS 12.5 firmware at $NSS_BIN"
        exit 1
    fi
    ACTUAL_NSS_SHA="$(sha256sum "$NSS_BIN" | awk '{print $1}')"
    if [ "$ACTUAL_NSS_SHA" != "$EXPECTED_NSS_SHA" ]; then
        echo "[-] NSS 12.5 SHA-256 mismatch: got $ACTUAL_NSS_SHA, expected $EXPECTED_NSS_SHA"
        exit 1
    fi
    for f in ifpp.bin ipue.bin ofpp.bin opue.bin; do
        [ -f "$MR7500_NSS_FW_DIR/$f" ] || { echo "[-] Missing EIP-197 microcode: $MR7500_NSS_FW_DIR/$f"; exit 1; }
    done
fi

# 2. Ensure upstream clone exists
if [ ! -d "$BUILD_DIR/.git" ]; then
    echo "[*] Cloning openwrt/openwrt main..."
    git clone --branch main --single-branch "$BASE_GIT" "$BUILD_DIR"
    git -C "$BUILD_DIR" checkout "$BASE_COMMIT"
fi
cd "$BUILD_DIR"

# 3. Feeds (register self-hosted mr7500_nss feed in nss mode)
if [ "$BUILD_MODE" = "nss" ]; then
    FEED_LINE="src-link mr7500_nss $OWRT_DIR/feeds/mr7500-nss"
    if ! grep -qxF "$FEED_LINE" "$BUILD_DIR/feeds.conf.default"; then
        sed -i '/^src-link mr7500_nss /d' "$BUILD_DIR/feeds.conf.default"
        echo "$FEED_LINE" >> "$BUILD_DIR/feeds.conf.default"
    fi
fi
if [ "$SKIP_FEED_UPDATE" != "1" ]; then
    if [ "$BUILD_MODE" = "nss" ]; then
        ./scripts/feeds update mr7500_nss
        ./scripts/feeds install -a -p mr7500_nss
    else
        ./scripts/feeds update -a
        ./scripts/feeds install -a
    fi
fi

# 4. Apply MR7500 base patches (idempotent check)
PATCH_LIST=("$OWRT_DIR"/patches/*.patch)
if git apply --check "${PATCH_LIST[0]}" 2>/dev/null; then
    for p in "${PATCH_LIST[@]}"; do
        echo "[apply] $(basename "$p")"
        git apply --check "$p"
        git apply "$p"
    done
else
    echo "[*] Patch 0001 already applied; verifying reverse-apply check..."
    for p in $(printf '%s\n' "${PATCH_LIST[@]}" | tac); do
        if [ "$BUILD_MODE" = "nss" ] && [[ "$(basename "$p")" == 0001-* ]] && grep -q 'ipq6018-nss.dtsi' "$BUILD_DIR/target/linux/qualcommax/dts/ipq6018-mr7500.dts" 2>/dev/null; then
            echo "  [nss-dts] $(basename "$p") superseded on DTS by dts-nss/ipq6018-mr7500.dts"
            continue
        fi
        git apply --reverse --check "$p"
        echo "  [verified] $(basename "$p")"
    done
fi

# 4b. Stage NSS 12.5 DTS, kernel files, kernel hook patches, and config fragment
if [ "$BUILD_MODE" = "nss" ]; then
    echo "[*] Staging MR7500 NSS 12.5 files, DTS, and kernel patches..."
    sync_if_changed() {
        local src="$1" dst="$2"
        mkdir -p "$(dirname "$dst")"
        if [ ! -f "$dst" ] || ! cmp -s "$src" "$dst"; then
            cp -f "$src" "$dst"
        fi
    }
    (cd "$OWRT_DIR/files-nss" && find . -type f | while read -r rel; do
        sync_if_changed "$OWRT_DIR/files-nss/$rel" "$BUILD_DIR/target/linux/qualcommax/$rel"
    done)
    sync_if_changed "$OWRT_DIR/dts-nss/ipq6018-mr7500.dts" "$BUILD_DIR/target/linux/qualcommax/dts/ipq6018-mr7500.dts"
    for pp in "$OWRT_DIR/patches-nss/"*.patch; do
        sync_if_changed "$pp" "$BUILD_DIR/target/linux/qualcommax/patches-6.18/$(basename "$pp")"
    done
    # Keep already-extracted build_dir DTSI files in sync
    for ldir in "$BUILD_DIR"/build_dir/target-*/linux-qualcommax_ipq60xx/linux-*/arch/arm64/boot/dts/qcom; do
        [ -d "$ldir" ] || continue
        for dtsi in "$OWRT_DIR/files-nss/files/arch/arm64/boot/dts/qcom/"*.dtsi; do
            [ -f "$dtsi" ] && sync_if_changed "$dtsi" "$ldir/$(basename "$dtsi")"
        done
    done
    KCFG="$BUILD_DIR/target/linux/qualcommax/ipq60xx/config-default"
    while IFS= read -r line; do
        case "$line" in
            ""|\#*)
                if [[ "$line" =~ ^#\ (CONFIG_[A-Z0-9_]+)\ is\ not\ set$ ]]; then
                    sym="${BASH_REMATCH[1]}"
                    sed -i "/^${sym}=/d; /^# ${sym} is not set$/d" "$KCFG"
                    echo "$line" >> "$KCFG"
                fi
                ;;
            CONFIG_*=*)
                sym="${line%%=*}"
                sed -i "/^${sym}=/d; /^# ${sym} is not set$/d" "$KCFG"
                echo "$line" >> "$KCFG"
                ;;
        esac
    done < "$OWRT_DIR/config/ipq60xx_nss_kernel_config_fragment"
    LC_ALL=C sort -u "$KCFG" -o "$KCFG"
fi

stage_profile_files() {
    local prof="$1"
    echo "[*] Staging rootfs overlay for profile '$prof' (mode '$BUILD_MODE')..."
    rm -rf "$BUILD_DIR/files"
    mkdir -p "$BUILD_DIR/files/lib/firmware/marvell"
    cp -a "$OWRT_DIR/files/." "$BUILD_DIR/files/"
    cp -f "$AQR_BLOB_SRC" "$BUILD_DIR/files/lib/firmware/marvell/AQR114C.cld"
    if [ "$prof" = "switch-ap" ]; then
        cp -a "$OWRT_DIR/config/profiles/switch-ap/files/." "$BUILD_DIR/files/"
    else
        rm -f "$BUILD_DIR"/build_dir/target-*/root-qualcommax/etc/uci-defaults/98-mr7500-switch-ap 2>/dev/null || true
    fi
}

NPROC=$(nproc 2>/dev/null || echo 4)
OUT_TARGET="$BUILD_DIR/bin/targets/qualcommax/ipq60xx"
if [ "$BUILD_MODE" = "nss" ]; then
    PROFILES_OUT="$BUILD_DIR/bin/targets/qualcommax/ipq60xx-profiles-nss"
    DIFFCFG="$OWRT_DIR/config/mr7500_upstream_nss_diffconfig"
else
    PROFILES_OUT="$BUILD_DIR/bin/targets/qualcommax/ipq60xx-profiles"
    DIFFCFG="$OWRT_DIR/config/mr7500_upstream_diffconfig"
fi
mkdir -p "$PROFILES_OUT"

run_profile_build() {
    local prof="$1" is_first="$2"
    local dest_sub="router-mode"
    [ "$prof" = "switch-ap" ] && dest_sub="switch-ap-mode"

    stage_profile_files "$prof"
    if [ "$is_first" = "1" ] && [ "$SKIP_DEFCONFIG" != "1" ]; then
        cp "$DIFFCFG" "$BUILD_DIR/.config"
        make defconfig
    fi

    echo "[*] Building OpenWrt 6.18 ($BUILD_MODE / $prof) with -j$NPROC..."
    if [ "$is_first" = "0" ]; then
        rm -rf "$BUILD_DIR"/build_dir/target-*/root-qualcommax
        make package/install -j"$NPROC"
    fi
    make -j"$NPROC"

    rm -rf "$PROFILES_OUT/$dest_sub"
    mkdir -p "$PROFILES_OUT/$dest_sub"
    cp -a "$OUT_TARGET"/*mr7500* "$OUT_TARGET/sha256sums" "$PROFILES_OUT/$dest_sub/"
    (cd "$PROFILES_OUT/$dest_sub" && grep linksys_mr7500 sha256sums > sha256sums.txt || true)

    "$SCRIPT_DIR/validate_artifacts.sh" "$PROFILES_OUT/$dest_sub" "$prof" "$BUILD_DIR" "$BUILD_MODE"
}

if [ "$BUILD_PROFILE" = "all" ]; then
    run_profile_build "router" "1"
    run_profile_build "switch-ap" "0"
    stage_profile_files "router"
else
    run_profile_build "$BUILD_PROFILE" "1"
fi

echo "=== BUILD AND VALIDATION COMPLETE ($BUILD_MODE) ==="
ls -lh "$PROFILES_OUT"/*/*mr7500*
