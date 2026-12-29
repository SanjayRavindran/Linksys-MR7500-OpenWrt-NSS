#!/usr/bin/env bash
# ==============================================================================
# Linksys MR7500 Vanilla Upstream OpenWrt (main / Linux 6.18) Reproducible Builder
# Supports: --profile router | switch-ap | all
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
BUILD_PROFILE="${BUILD_PROFILE:-router}"
SKIP_FEED_UPDATE="${SKIP_FEED_UPDATE:-0}"
SKIP_DEFCONFIG="${SKIP_DEFCONFIG:-0}"

while [ "$#" -gt 0 ]; do
    case "$1" in
        --profile) BUILD_PROFILE="$2"; shift 2 ;;
        -h|--help) echo "Usage: $0 [--profile router|switch-ap|all]"; exit 0 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

case "$BUILD_PROFILE" in
    router|switch-ap|all) ;;
    *) echo "[-] Invalid profile '$BUILD_PROFILE'"; exit 1 ;;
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

# 2. Ensure upstream clone exists
if [ ! -d "$BUILD_DIR/.git" ]; then
    echo "[*] Cloning openwrt/openwrt main..."
    git clone --branch main --single-branch "$BASE_GIT" "$BUILD_DIR"
    git -C "$BUILD_DIR" checkout "$BASE_COMMIT"
fi
cd "$BUILD_DIR"

# 3. Feeds
if [ "$SKIP_FEED_UPDATE" != "1" ]; then
    ./scripts/feeds update -a
    ./scripts/feeds install -a
fi

# 4. Apply MR7500 patches (idempotent check)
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
        git apply --reverse --check "$p"
        echo "  [verified] $(basename "$p")"
    done
fi

stage_profile_files() {
    local prof="$1"
    echo "[*] Staging rootfs overlay for profile '$prof'..."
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
PROFILES_OUT="$BUILD_DIR/bin/targets/qualcommax/ipq60xx-profiles"
mkdir -p "$PROFILES_OUT"

run_profile_build() {
    local prof="$1" is_first="$2"
    local dest_sub="router-mode"
    [ "$prof" = "switch-ap" ] && dest_sub="switch-ap-mode"

    stage_profile_files "$prof"
    if [ "$is_first" = "1" ] && [ "$SKIP_DEFCONFIG" != "1" ]; then
        cp "$OWRT_DIR/config/mr7500_upstream_diffconfig" "$BUILD_DIR/.config"
        make defconfig
    fi

    echo "[*] Building OpenWrt 6.18 ($prof) with -j$NPROC..."
    if [ "$is_first" = "0" ]; then
        rm -rf "$BUILD_DIR"/build_dir/target-*/root-qualcommax
        make package/install -j"$NPROC"
    fi
    make -j"$NPROC"

    rm -rf "$PROFILES_OUT/$dest_sub"
    mkdir -p "$PROFILES_OUT/$dest_sub"
    cp -a "$OUT_TARGET"/*mr7500* "$OUT_TARGET/sha256sums" "$PROFILES_OUT/$dest_sub/"
    (cd "$PROFILES_OUT/$dest_sub" && grep linksys_mr7500 sha256sums > sha256sums.txt || true)

    "$SCRIPT_DIR/validate_artifacts.sh" "$PROFILES_OUT/$dest_sub" "$prof" "$BUILD_DIR"
}

if [ "$BUILD_PROFILE" = "all" ]; then
    run_profile_build "router" "1"
    run_profile_build "switch-ap" "0"
    stage_profile_files "router"
else
    run_profile_build "$BUILD_PROFILE" "1"
fi

echo "=== BUILD AND VALIDATION COMPLETE ==="
ls -lh "$PROFILES_OUT"/*/*mr7500*
