#!/usr/bin/env bash
# ==============================================================================
# Linksys MR7500 Upstream U-Boot (v2026.10, ARM64) Reproducible Builder
# Outputs:
#   build/u-boot.elf
#   build/u-boot-mr7500-mbn.elf      (MBN v6 unsigned SHA-384 hash wrapper)
#   build/u-boot-mr7500-ramboot.itb  (AArch64 FIT for safe RAM-boot test)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UBOOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_TREE="${UBOOT_BUILD_TREE:-$HOME/u-boot-mr7500}"
UPSTREAM_PIN="$(cat "$UBOOT_DIR/UPSTREAM_PIN")"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
NPROC="$(nproc 2>/dev/null || echo 4)"

if [ ! -d "$BUILD_TREE/.git" ]; then
    echo "[*] Cloning u-boot/u-boot..."
    git clone https://github.com/u-boot/u-boot.git "$BUILD_TREE"
fi

cd "$BUILD_TREE"
if git diff --quiet && git diff --cached --quiet; then
    if ! git apply --reverse --check "$UBOOT_DIR"/patches/*.patch 2>/dev/null; then
        git checkout -f "$UPSTREAM_PIN"
        for p in "$UBOOT_DIR"/patches/*.patch; do
            echo "[apply] $(basename "$p")"
            git apply --check "$p"
            git apply "$p"
        done
    fi
fi

make O=build CROSS_COMPILE="$CROSS_COMPILE" linksys_mr7500_defconfig
make O=build CROSS_COMPILE="$CROSS_COMPILE" -j"$NPROC"

python3 "$SCRIPT_DIR/mkmbn_elf.py" --self-test
python3 "$SCRIPT_DIR/mkmbn_elf.py" \
    --input build/u-boot.elf \
    --output build/u-boot-mr7500-mbn.elf \
    --hash-vaddr 0x4a500000 \
    --image-id 21

cat > build/u-boot-mr7500-ramboot.its << 'ITS'
/dts-v1/;

/ {
	description = "Linksys MR7500 Upstream U-Boot v2026.10 Stage 2A (RAM-boot test)";
	#address-cells = <1>;

	images {
		uboot {
			description = "Upstream U-Boot v2026.10 ARM64 (MR7500 Stage 2A)";
			data = /incbin/("u-boot-nodtb.bin");
			type = "kernel";
			arch = "arm64";
			os = "linux";
			compression = "none";
			load = <0x4a400000>;
			entry = <0x4a400000>;
			hash-1 {
				algo = "sha256";
			};
		};
		fdt {
			description = "Linksys MR7500 Stage 2A DTB";
			data = /incbin/("u-boot.dtb");
			type = "flat_dt";
			arch = "arm64";
			compression = "none";
			hash-1 {
				algo = "sha256";
			};
		};
	};

	configurations {
		default = "config-1";
		config-1 {
			description = "MR7500 Upstream U-Boot v2026.10 RAM-boot";
			kernel = "uboot";
			fdt = "fdt";
		};
	};
};
ITS

./build/tools/mkimage -f build/u-boot-mr7500-ramboot.its build/u-boot-mr7500-ramboot.itb
echo "=== U-Boot Stage 2A Artifacts ==="
ls -lh build/u-boot.elf build/u-boot-mr7500-mbn.elf build/u-boot-mr7500-ramboot.itb
sha256sum build/u-boot.elf build/u-boot-mr7500-mbn.elf build/u-boot-mr7500-ramboot.itb
