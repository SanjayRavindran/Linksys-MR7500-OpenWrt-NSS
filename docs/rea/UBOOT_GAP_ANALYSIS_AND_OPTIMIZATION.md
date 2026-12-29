# Linksys MR7500 — Stock `0_APPSBL` vs. Upstream U-Boot `v2026.10` Gap Analysis & Optimization

**Date:** 2026-12-29
**Baseline:** Stock `0_APPSBL_uboot.bin` (ELF32 ARMv7 @ `0x4a400000`, SHA-256 `09a5922723940f8a9b2aa10b8a997d9f22e9863b581c80416fa13cd9efadc947`, 78 registered commands) vs. Upstream `u-boot/u-boot` **`v2026.10`** (`5508406582f6f7120dce0c4b3059819a41788db2`, AArch64 ELF64, Stage 2A).

> [!CAUTION]
> **DO NOT FLASH Stage 2A to `0:APPSBL` (`mtd7`) yet.** Stage 2A is for safe **volatile RAM-boot (`u-boot-mr7500-ramboot.itb`)** until all 3 Stage 2B/3 flash-safety gates in Section 5 are complete and UART-verified.

---

## 1. Executive Summary

| Category | Stock `0_APPSBL` (QSDK 2016) | Upstream `v2026.10` Stage 2A |
|---|---|---|
| CPU ISA / Execution | ARMv7 32-bit (`ELF32`) | **ARMv8-A AArch64 (`ELF64`)** |
| MMU / Caches / XPU Safety | Legacy ARMv7 L1/L2 | **ARM64 MMU + I/D-Cache + `tz_region@4a600000` `PTE_TYPE_FAULT` carveout** |
| Dual-Slot Boot (`boot_part` / `auto_recovery`) | `u_env` (`mtd10`) + `s_env` (`mtd11`) | **100% env-compatible + `CONFIG_BOOTCOUNT_LIMIT` (`bootlimit=3`) + `altbootcmd`** |
| TFTP Performance | Legacy lock-step (1 block ACK, 512/1468 B) | **RFC 7440 Windowed TFTP (`TFTP_WINDOWSIZE=4`, `TFTP_BLOCKSIZE=1468`, `TFTP_TSIZE=y`) — 3–4× faster** |
| Recovery Methods | Serial + `tftp` (requires external TFTP server) | **`tftpsrv` (push-mode!), `tftp`, `tftpput`, `wget` (HTTP), USB `fatload`/`ext4load`, `loadb`/`loads`, 10-item ANSI `bootmenu`** |
| Hardware Buttons / RGB LEDs | Not exposed interactively | **Reset (GPIO 56 → Amber + recovery), WPS (GPIO 37 → Green + slot swap), Blue/Red/Green/USB GPIO LEDs** |
| Network Path (Current) | IPQ6018 PPE + EDMA v1 + QCA8075 | **USB 3.0 Host (`QUSB2` + `DWC3`) + USB Ethernet (`ASIX`/`AX88179`/`RTL8152`/`SMSC95XX`)** *(PPE/EDMA = Stage 2B)* |
| NAND / UBI Driver (Current) | `qcom,qpic-nand.1.5.20` + BAM | **CLI ready (`mtd`/`ubi`/`ubifs`/`smeminfo`); `qcom_qpic_nand` driver = Stage 2B** |
| Image Verification & Compression | Basic FIT/uImage, GZIP | **FIT SHA-256 / SHA-384 + GZIP / LZMA / ZSTD / LZ4 + pre-erase `iminfo` guard** |

---

## 2. Complete 78-Command Stock Parity Matrix

Legend: **✅ Present** | **🔄 Enhanced/Replaced** | **⏳ Stage 2B (Driver Pending)** | **🚫 Intentionally Omitted (Security/Unused)**

| # | Stock Command (`0_APPSBL` VA) | Stock Purpose | Upstream `v2026.10` Stage 2A Status | Notes |
|---|---|---|---|---|
| 1 | `aq_load_fw` (`0x4a443bb0`) | Load AQR PHY FW over MDIO | ⏳ Optional / Linux-managed | Linux `0986` loads `AQR114C.cld` `v5.6.5` cleanly with deferred rootfs loading; `aq_phy_restart` resets & probes C45 |
| 2 | `aq_phy_restart` (`0x4a4430d0`) | Reset AQR114C via GPIO 77 | ✅ **Present** (`board/qualcomm/mr7500/mr7500.c`) | Asserts GPIO 77 low 100 ms, deasserts 250 ms, reads C45 `1:0x0002/0x0003` & `30:0x0020` |
| 3 | `base` (`0x4a413ce0`) | Memory address offset | ✅ Present (`CONFIG_CMD_MEMORY`) | Upstream equivalent |
| 4 | `bdinfo` (`0x4a40f018`) | Print board info struct | ✅ Present (`CONFIG_CMD_BDI`) | Upstream equivalent |
| 5 | `bootelf` (`0x4a40f568`) | Boot ELF from memory | ✅ Present (`CONFIG_CMD_BOOTELF`) | Useful for chainloading ELF payloads |
| 6 | `bootipq` (`0x4a4041b8`) | QCA flash boot helper | 🔄 Replaced by `bootpart1`/`bootpart2`/`bootcmd` | Stock `bootcmd` already bypasses `bootipq` when `auto_recovery=yes` |
| 7 | `bootm` (`0x4a40c478`) | Boot FIT / legacy image | ✅ Present (`CONFIG_FIT=y`) | Adds SHA-256/384, GZIP/LZMA/ZSTD/LZ4 |
| 8 | `bootp` (`0x4a41995c`) | BOOTP/TFTP netboot | ✅ Present (`CONFIG_CMD_BOOTP`) | Works over USB Ethernet in Stage 2A |
| 9 | `bootvx` (`0x4a40f718`) | Boot VxWorks | 🚫 Omitted | Unused on MR7500 OpenWrt |
| 10 | `bootz` (`0x4a40c5fc`) | Boot 32-bit zImage | 🔄 Replaced by `booti` (`CONFIG_CMD_BOOTI`) | AArch64 uses `booti` / FIT `bootm` |
| 11 | `canary` (`0x4a40c378`) | Stack canary self-test | 🚫 Omitted | Internal QSDK debug test |
| 12 | `chpart` (`0x4a417bd0`) | Change active MTD part | ✅ Present (`CONFIG_CMD_MTDPARTS`) | Upstream `mtdparts`/`mtd` |
| 13 | `cmp` (`0x4a413b78`) | Memory compare | ✅ Present | Upstream |
| 14 | `coninfo` (`0x4a40f330`) | Console device info | ✅ Present | Upstream |
| 15 | `cp` (`0x4a413d20`) | Memory copy | ✅ Present | Upstream |
| 16 | `crc32` (`0x4a413df8`) | CRC32 checksum | ✅ Present (`CONFIG_CMD_CRC32`) | Upstream |
| 17 | `dcache` (`0x4a40f2a8`) | D-cache control | ✅ Present (`CONFIG_CMD_CACHE`) | Enabled by default w/ TZ XPU fault carveout |
| 18 | `devinfo` (`0x4a42650c`) | Read/show Linksys `devinfo` | ✅ **Present** (`mr7500.c`) | `devinfo load <addr> [len]`, `show`, `get <key>`, `apply` (sets `ethaddr` + `serial#`); NAND read = Stage 2B |
| 19 | `dhcp` (`0x4a419974`) | DHCP/TFTP boot | ✅ Present (`CONFIG_CMD_DHCP`) | Upstream |
| 20 | `dm` (`0x4a45ce8c`) | Driver model inspect | ✅ Present (`CONFIG_CMD_DM`) | Upstream |
| 21 | `echo` (`0x4a40f3e0`) | Echo text | ✅ Present | Upstream |
| 22 | `editenv` (`0x4a42180c`) | Edit env var | ✅ Present (`CONFIG_CMD_EDITENV`) | Upstream |
| 23 | `env` (`0x4a420a78`) | Env commands | ✅ Present | Upstream |
| 24 | `erase` (`0x4a411d24`) | Legacy NOR flash erase | 🔄 Replaced by `mtd erase` | MR7500 has SLC NAND, no NOR |
| 25 | `exectzt` (`0x4a4044f8`) | Run QTEE TZ test | 🚫 Omitted | Proprietary QCOM test |
| 26 | `exit` (`0x4a40fa78`) | Exit hush script | ✅ Present | Upstream |
| 27 | `false` (`0x4a41b810`) | Return failure | ✅ Present | Upstream |
| 28 | `flash` (`0x4a411ec8`) | QCA partition flasher | 🔄 Replaced by `tftp_flash_slot1`/`2` + `mtd write` | Adds mandatory `iminfo` verification before erase! |
| 29 | `flasherase` (`0x4a411ec8`) | QCA partition erase | 🔄 Replaced by `mtd erase` | Upstream |
| 30 | `flinfo` (`0x4a411d3c`) | Legacy NOR flash info | 🔄 Replaced by `mtd list` | MR7500 has SLC NAND |
| 31 | `fuseipq` (`0x4a404264`) | Blow QFPROM eFuses | 🚫 **Intentionally Omitted (Safety)** | Prevents irreversible bricking / secure-boot lock |
| 32 | `go` (`0x4a40c40c`) | Jump to RAM address | ✅ Present | Upstream |
| 33 | `help` (`0x4a40d83c`) | Command help | ✅ Present | Upstream |
| 34 | `i2c` (`0x4a412470`) | I2C subsystem | 🚫 Not wired on MR7500 | No I2C peripherals required for boot |
| 35 | `icache` (`0x4a40f220`) | I-cache control | ✅ Present (`CONFIG_CMD_CACHE`) | Enabled by default |
| 36 | `imxtract` (`0x4a420588`) | Extract FIT/uImage subimage | ✅ Present (`CONFIG_CMD_XIMG`) | Upstream |
| 37 | `ipq_mdio` (`0x4a4425e8`) | Raw IPQ MDIO access | 🔄 Replaced by `mdio` (with **C45**) | `drivers/net/mdio-ipq4019.c` upgraded with full C45 R/W |
| 38 | `is_sec_boot_enabled` (`0x4a404488`) | Check secure boot fuse | 🚫 Omitted (verified unsigned `0:APPSBL`) | Confirmed via `0_APPSBL` MBN v6 `sig_sz=0, cert_sz=0` |
| 39 | `itest` (`0x4a413860`) | Integer/string test | ✅ Present (`CONFIG_CMD_ITEST`) | Upstream |
| 40 | `loop` (`0x4a4139a8`) | Infinite memory loop | 🚫 Omitted | Rarely used debug command |
| 41 | `md` (`0x4a413a94`) | Memory display | ✅ Present | Upstream |
| 42 | `mii` (`0x4a4146e4`) | MII PHY utility | ✅ Present (`CONFIG_CMD_MII`) | Upstream |
| 43 | `mm` (`0x4a4141d4`) | Memory modify | ✅ Present | Upstream |
| 44 | `mmc` (`0x4a41505c`) | MMC/eMMC sub-system | 🚫 Not populated on MR7500 | MR7500 is NAND-only |
| 45 | `mmcinfo` (`0x4a415bb0`) | Display MMC info | 🚫 Not populated on MR7500 | MR7500 is NAND-only |
| 46 | `mtdparts` (`0x4a417ca4`) | MTD partition layout | ✅ Present (`CONFIG_CMD_MTDPARTS`) | Auto-populated via `smeminfo mtdparts` |
| 47 | `mtest` (`0x4a413e40`) | RAM read/write test | ✅ Present (`CONFIG_CMD_MEMTEST`) | Upstream |
| 48 | `mw` (`0x4a4138e8`) | Memory write | ✅ Present | Upstream |
| 49 | `nand` (`0x4a4183fc`) | NAND sub-system | ⏳ Stage 2B (`qcom_qpic_nand`) | `CONFIG_CMD_MTD` ready; driver port required |
| 50 | `nboot` (`0x4a419400`) | Boot from NAND | ⏳ Stage 2B (`qcom_qpic_nand`) | Uses `mtd read` / `nand read` once driver lands |
| 51 | `nm` (`0x4a4141dc`) | Memory modify (fixed) | ✅ Present | Upstream |
| 52 | `part` (`0x4a419da4`) | Disk partition table | ✅ Present (`CONFIG_CMD_PART`) | For USB FAT/EXT4 recovery media |
| 53 | `pci` (`0x4a41a39c`) | PCIe config space | ⏳ Not needed in bootloader | QCN9074 Wi-Fi 6E initialized by Linux `ath11k_pci` |
| 54 | `ping` (`0x4a4199c0`) | ICMP echo | ✅ Present (`CONFIG_CMD_PING`) | Upstream |
| 55 | `printenv` (`0x4a420ba0`) | Print env vars | ✅ Present | Upstream |
| 56 | `protect` (`0x4a411d2c`) | NOR write protect | 🚫 NOR-only | MR7500 is SLC NAND |
| 57 | `reset` (`0x4a403000`) | Reboot SoC | ✅ Present (`CONFIG_SYSRESET_QCOM_PSHOLD`) | Uses `0x004ab000` `qcom,pshold` |
| 58 | `run` (`0x4a4274c8`) | Run env script | ✅ Present | Upstream |
| 59 | `runmulticore` (`0x4a404878`) | Wake secondary cores | 🚫 Linux handles PSCI SMP | U-Boot runs cleanly on CPU0 with PSCI 1.0 |
| 60 | `saveenv` (`0x4a420940`) | Save env to flash | ⏳ Stage 2B (`u_env` MTD backend) | In-memory env works; persistent save awaits `qcom_qpic_nand` |
| 61 | `secure_authenticate` (`0x4a404348`) | SCM auth check | 🚫 Omitted (unsigned `0:APPSBL`) | Not required for custom firmware |
| 62 | `setenv` (`0x4a421188`) | Set env var | ✅ Present | Upstream |
| 63 | `setexpr` (`0x4a41b670`) | Expression evaluation | ✅ Present (`CONFIG_CMD_SETEXPR`) | Upstream |
| 64 | `sf` (`0x4a41a7bc`) | SPI NOR flash | 🚫 Not populated on MR7500 | MR7500 is NAND-only |
| 65 | `showvar` (`0x4a40a188`) | Show hush locals | ✅ Present | Upstream |
| 66 | `sleep` (`0x4a414fec`) | Delay | ✅ Present | Upstream |
| 67 | `smeminfo` (`0x4a401c44`) | Dump SMEM flash/ptable | ✅ **Present** (`mr7500.c`) | Parses SMEM item `9` (`0x55ee73aa`/`0xe35ebddb`), prints all 20 parts; `smeminfo mtdparts` exports env |
| 68 | `source` (`0x4a40ef90`) | Run FIT/RAM script | ✅ Present (`CONFIG_CMD_SOURCE`) | Upstream |
| 69 | `test` (`0x4a41b820`) | Shell test | ✅ Present | Upstream |
| 70 | `tftp` (`0x4a419980`) | TFTP download | 🔄 **Enhanced** (`WINDOWSIZE=4`, `BLOCKSIZE=1468`, `TSIZE=y`) | RFC 7440 windowed TFTP, 3–4× faster |
| 71 | `tftpput` (`0x4a419968`) | TFTP upload | ✅ Present (`CONFIG_CMD_TFTPPUT`) | Useful for RAM/dump uploads |
| 72 | `true` (`0x4a41b818`) | Return success | ✅ Present | Upstream |
| 73 | `tzt` (`0x4a404720`) | Load & run TZT | 🚫 Omitted | Proprietary QCOM test |
| 74 | `uart` (`0x4a44529c`) | UART sub-system | ✅ Present (`CONFIG_MSM_SERIAL`) | BLSP1 UART3 @ `0x078b1000`, `115200 8N1` |
| 75 | `ubi` (`0x4a41c170`) | UBI volume commands | ✅ Present (`CONFIG_CMD_UBI`, `CONFIG_CMD_UBIFS`) | Ready for Stage 2B NAND backend |
| 76 | `usb` (`0x4a41d38c`) | USB host sub-system | ✅ Present (`QUSB2` + `DWC3` + `xHCI`) | Supports USB mass storage + USB Ethernet dongles |
| 77 | `usbboot` (`0x4a41d154`) | Boot from USB | ✅ Present (`usb_ramboot` macro) | Supports `fatload`/`ext4load` recovery images |
| 78 | `version` (`0x4a40d880`) | Print version | ✅ Present | Reports `U-Boot 2026.10` |

### New Commands & Features Added Beyond Stock
- **`tftpsrv`** (`CONFIG_CMD_TFTPSRV`) — Push-mode TFTP server: send a firmware image from any PC with `tftp -i 192.168.1.1 PUT openwrt.itb` (no TFTP daemon setup needed!).
- **`wget`** (`CONFIG_CMD_WGET`) — Download firmware images directly over HTTP/TCP.
- **`dns`** (`CONFIG_CMD_DNS`) — Resolve hostnames over network recovery.
- **`bootmenu`** (`CONFIG_CMD_BOOTMENU`) — Interactive 10-entry ANSI UART recovery & slot-selection menu.
- **`button` / `led` / `gpio`** (`CONFIG_CMD_BUTTON`, `CONFIG_CMD_LED`, `CONFIG_CMD_GPIO`) — Live Reset (GPIO 56), WPS (GPIO 37), and RGB LED diagnostics.
- **`loadb` / `loads`** — Kermit / S-Record serial fallback loading when no USB or Ethernet adapter is attached.
- **`sha256sum`** (`CONFIG_CMD_SHA256`) + **`md5sum`** — Verify image digests in RAM before flashing.
- **`clk` / `pinmux`** — Live GCC clock and TLMM pinmux inspection over UART.
- **Hardware-button boot behavior:**
  - Hold **Reset (GPIO 56)** at boot → **Amber** LED (Red+Green), prints recovery banner, selects recovery (`bootmenu` / `tftpsrv_recover`).
  - Hold **WPS (GPIO 37)** at boot → **Green** LED, automatically swaps `boot_part` (`1 ↔ 2`).
- **Pre-erase safety guard:** `tftp_flash_slot1` and `tftp_flash_slot2` run `iminfo $loadaddr` **before** touching flash, refusing to erase if a download is truncated or corrupt.

---

## 3. Exact Performance Optimizations

1. **ARM64 MMU + Full L1 I-Cache & L1/L2 D-Cache (`enable_caches()`):**
   - Upstream `arch/arm/mach-snapdragon/board.c` already builds normal cacheable DRAM mappings and enables both I-cache and D-cache.
   - Added `qcom,ipq6018` to `carve_out_reserved_memory()` and marked **only** `tz_region@4a600000` (`0x4a600000..0x4aa00000`, 4 MiB, 2 MiB-aligned) as `no-map` (`PTE_TYPE_FAULT`) in `ipq6018-linksys-mr7500-u-boot.dtsi`. This prevents Cortex-A53 speculative prefetches from faulting against TrustZone XPU while leaving U-Boot (`0x4a400000`) and SMEM (`0x4aa00000`) cleanly accessible.
2. **RFC 7440 Windowed TFTP (`CONFIG_TFTP_WINDOWSIZE=4`, `CONFIG_TFTP_BLOCKSIZE=1468`, `CONFIG_TFTP_TSIZE=y`):**
   - Cuts RTT overhead by 4× during image transfers and matches standard 1500-byte Ethernet MTU without IP fragmentation.
3. **Zero-Copy Modern Decompressors (`ZSTD`, `LZ4`, `LZMA`, `GZIP`):**
   - Supports OpenWrt FIT images compressed with any modern algorithm and raises `CONFIG_SYS_BOOTM_LEN` to `64 MiB` (`0x4000000`).
4. **Reduced `bootdelay=2`:**
   - Matches stock Linksys responsiveness while keeping a clean UART interrupt window.

---

## 4. Stock-Compatible Hardware & Partition Reference

- **SOC / DRAM:** Qualcomm IPQ6018 (`4× Cortex-A53`), `512 MiB` DDR3L (`0x40000000..0x5fffffff`).
- **UART:** `blsp1_uart3` (`0x078b1000`, `gpio44`/`gpio45`, `115200 8N1`).
- **MDIO / PHYs:** `mdio@90000` (`gpio64` MDC / `gpio65` MDIO, `reset-gpios = <&tlmm 75 GPIO_ACTIVE_LOW>`):
  - `qca8075` C22 PHYs `0..3` (`PSGMII`)
  - `aqr114c` C45 PHY `8` (`0x31c31c22`, `reset-gpios = <&tlmm 77 GPIO_ACTIVE_LOW>`, `USXGMII`)
- **USB 3.0 Port:** `usb3@8af8800` / `dwc_0@8a00000`, `qusb_phy_0@79000` (enabled HS host mode in Stage 2A), VBUS `GPIO 25` active-low.
- **Buttons / LEDs / BT Reset:** Reset `GPIO 56` (active-low), WPS `GPIO 37` (active-low), System Blue `GPIO 29`, USB Blue `GPIO 30`, System Red `GPIO 31`, System Green `GPIO 32`, CSR8811 BT reset `GPIO 34` (held low).
- **QPIC NAND (Stage 2B target):** `qpic_nand@79b0000` + `qpic_bam@7984000` (`qcom,qpic-nand.1.5.20`, 3 BAM FIFOs × 64 descriptors, BCH4 codeword `0x210` / 528 B per 512 B step).
- **PPE / EDMA / UNIPHY (Stage 2B target):** PPE `0x3a000000`, EDMA v1 `0x3ab00000`, UNIPHY0 `0x07a00000`, UNIPHY1 `0x07a10000` (poll `idx * 0x10000 + 0x07a001e0 & 0x80`).

---

## 5. Honest 3-Item Stage 2B / Stage 3 Gate (Required Before Flashing `0:APPSBL`)

1. **Port `qcom_qpic_nand` driver** (`QPIC v1.5.20` @ `0x079b0000` + `BAM` @ `0x07984000`, 3 FIFOs × 64 descs, BCH4 `0x210` codeword) — vanilla U-Boot `v2026.10` contains **zero** Qualcomm QPIC/BAM NAND drivers. Required for NAND boot, `devinfo` flash reads, and persistent `u_env`/`s_env` `saveenv`.
2. **Port `ipq6018_ppe_edma` driver** (`PPE` @ `0x3a000000` + `EDMA v1` @ `0x3ab00000` + `UNIPHY0/1` calibration + `QCA8075` PSGMII switch init) — vanilla U-Boot `v2026.10` only has `essedma.c` for IPQ4019. Required for native RJ45 LAN/WAN TFTP recovery without a USB Ethernet adapter.
3. **Verify `0_QSEE` (`TZ.WNS.5.1-00127`) AArch32 vs. AArch64 `0:APPSBL` handoff** — REA disassembly of `0_QSEE_trustzone.bin` `PH[6]` (`0x086020a8..0x086020b4`) shows `SCR_EL3=0x25` (`RW=0`, **AArch32**) and `SPSR_EL3=0x1d3` (**SVC32**) on the default cold-boot branch (while `EL1h` `0x1c5` exists at `0x08601164`). Either confirm `0_SBL1` + `0_QSEE` accepts `ELF64` AArch64 `0:APPSBL` safely or add an ARMv7-to-AArch64 trampoline / chainloader.
