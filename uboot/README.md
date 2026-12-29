# Linksys MR7500 — Upstream U-Boot (`v2026.10`, ARM64, Stage 2A v3)

See [UBOOT_GAP_ANALYSIS_AND_OPTIMIZATION.md](../docs/rea/UBOOT_GAP_ANALYSIS_AND_OPTIMIZATION.md) for the complete 78-command stock `0_APPSBL` parity matrix and [UBOOT_AND_BOOTCHAIN_ANALYSIS.md](../docs/rea/UBOOT_AND_BOOTCHAIN_ANALYSIS.md) for the `@rea` Ghidra analysis of `0_APPSBL` and `0_QSEE`.

> [!CAUTION]
> ### DISCLAIMER & LIMITATION OF LIABILITY
> **The author(s), contributors, and maintainers are NOT responsible for bricked devices, damaged hardware, lost calibration data, bootloops, or voided warranties resulting from building, RAM-booting, or flashing U-Boot.**
> **DO NOT flash `0:APPSBL` (`mtd7`) with Stage 2A.** All Stage 2A testing MUST be performed strictly via volatile RAM-boot (`tftp` + `bootm 0x44000000`) until all 3 Stage 2B/3 gates below are completed and UART-verified. **PROCEED STRICTLY AT YOUR OWN RISK.**

> [!NOTE]
> Developed with AI coding assistance and empirically verified via live UART (`115200 8N1`) RAM-boot telemetry on physical Linksys MR7500 hardware.

## 1. Signed vs. Unsigned Boot Chain Policy

| Partition | Container | Auth Status | Policy |
|---|---|---|---|
| `0:SBL1` (`mtd0`) | MBN + ELF32 @ `0x2800` | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:QSEE` (`mtd2`) | ELF64 (`TZ.WNS.5.1-00127`) | **Signed** (`sig_sz=0x100`, `cert_sz=0x3000`) | Keep untouched |
| `0:DEVCFG` (`mtd3`) | ELF64 | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:RPM` (`mtd4`) | ELF32 (Cortex-M3) | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:CDT` (`mtd5`) | Raw DDR config table | Metadata | Keep untouched |
| **`0:APPSBL` (`mtd7`)** | **MBN v6 ELF (`image_id=21`)** | **Unsigned** (`sig_sz=0`, `cert_sz=0`, **SHA-384 hash table only**) | **Upstream U-Boot target (after Stage 2B/3)** |

**Proprietary blobs in upstream U-Boot `v2026.10` Stage 2A v3:** **ZERO** (100% open-source AArch64 build; `mkmbn_elf.py` only computes SHA-384 hashes over ELF segments).

## 2. Stage 2A v3 Features (Live RAM-Boot Verified 2026-12-29)

Built from vanilla upstream `u-boot/u-boot` **`v2026.10`** (`5508406582f6f7120dce0c4b3059819a41788db2`, `mr7500-stage1` commit `e4ea9726`, exported patch `uboot/patches/0001-*.patch`):

* **FIT RAM-boot Address:** Load/Entry **`0x42000000`** (avoids collision with running stock `0_APPSBL` relocated at `0x4A400000`), `u-boot.bin` payload (`780,724 B`).
* **ARM64 MMU + I/D-Cache + XPU TZ Carveout:** Exactly 1 `no-map` region (`memory@4a600000`, `tz`, 4 MiB); `q6_region` sized to `0x3700000`; `board_late_init()` LMB buffers scaled cleanly for `512 MiB` RAM (`loadaddr=48000000`, `ramdisk_addr_r=46000000`, `fdt_addr_r=4e400000`).
* **MDIO C22 + C45 (`mdio@90000`):** Verified live after removing duplicate `reset-gpios` request in `mdio-ipq4019.c` and calling `dm_mdio_reset(mdio)` in `misc_init_r()` (`reset-delay-us = <10000>`, `reset-post-delay-us = <50000>`):
  * QCA8075 (`0`): `0x004dd0b1` (`2=0x4d`, `3=0xd0b1`)
  * AQR114C (`8`): `0x31c31c22` (`1.2=0x31c3`, `1.3=0x1c22`); CLI parses devad as hex (`0x1e.0x20`, not `30.0x20`).
  * `aq_phy_restart` toggles GPIO 77 (`soc77`) cleanly and reads `PHYID=0x31c31c22, MMD30:0x0020=0x0000` (expected immediately after hard reset prior to FW upload).
* **USB 3.0 / DWC3 xHCI (`usb@8a00000`):** Verified live with `qcom,select-utmi-as-pipe-clk;`, `usb0_master_clk_src` (`133.33 MHz` via `GPLL0`), `usb0_mock_utmi_clk_src` (`24 MHz` via `XO`), non-polled `GCC_USB0_PIPE_CLK`, and `usb0_pipe_clk_src` (`0x3e048` bits `[9:8]`) muxed to `P_XO` (`2 << 8`). `usb start` enumerates `Bus usb@8a00000: 1 USB Device(s) found` cleanly with zero `-110` timeout.
* **LEDs, Buttons & SMEM:** `led-state` GPIO pinmux (`system-blue on`, `usb-blue/system-red/system-green off`), `button list` (`wps`/`reset off`), `smeminfo` v4 (20 partitions).
* **RFC 7440 Windowed TFTP, Recovery & `devinfo`:** `TFTP_WINDOWSIZE=4`, `TFTP_BLOCKSIZE=1468`, `tftpsrv`, `wget`, USB mass storage/Ethernet, interactive `bootmenu`, `devinfo`.

## 3. Latest Verified Artifacts (`2026-12-29`)

* `build/u-boot-mr7500-ramboot.itb`: `f14bc2899498965d443fa5579288afcf2ad7fe721a1eb6510394806c7cc29d4d` (`780,724 B`)
* `build/u-boot-mr7500-mbn.elf`: `b894df44dde1313a9455c7aaec1512f8b37006aaa5f27ffe7d77adc6fe9b7929`
* `build/u-boot.elf`: `bded5f5034a74c56056b8dd73d13c04410a2f6abd97e37c77bf1b2e1b76c3241`

## 4. Mandatory 3-Item Stage 2B / 3 Gate (Before Replacing `0:APPSBL` in Flash)

1. **Port `qcom_qpic_nand` driver** (`QPIC v1.5.20` @ `0x079b0000` + `BAM` @ `0x07984000`, BCH4 `0x210` codeword) for NAND boot, `devinfo` flash reads, and persistent `u_env`/`s_env` `saveenv`.
2. **Port `ipq6018_ppe_edma` driver** (`PPE` @ `0x3a000000` + `EDMA v1` @ `0x3ab00000` + `UNIPHY0/1` + `QCA8075` PSGMII) for native RJ45 recovery.
3. **Verify `0_QSEE` (`TZ.WNS.5.1-00127`) AArch32 vs. AArch64 cold-boot handoff** (`PH[6]` @ `0x086020a8..0x086020b4`).

## 5. Building & Safe Volatile RAM-Boot Test

```bash
bash uboot/scripts/build_uboot.sh
```

> **Stock CBT U-Boot note:** Stock U-Boot uses `tftp` (not `tftpboot`) and takes ~15–22s after interrupting `Hit any key` while loading AQR114C IRAM before displaying `IPQ6018# `.

```text
setenv serverip <TFTP_HOST_IP>
setenv ipaddr 192.168.1.91
tftp 0x44000000 u-boot-mr7500-ramboot.itb
bootm 0x44000000
```
