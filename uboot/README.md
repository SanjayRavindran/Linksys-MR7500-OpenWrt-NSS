# Linksys MR7500 — Upstream U-Boot (`v2026.10`, ARM64)

See [UBOOT_GAP_ANALYSIS_AND_OPTIMIZATION.md](../docs/rea/UBOOT_GAP_ANALYSIS_AND_OPTIMIZATION.md) for the complete 78-command stock `0_APPSBL` parity matrix and optimization analysis, and [UBOOT_AND_BOOTCHAIN_ANALYSIS.md](../docs/rea/UBOOT_AND_BOOTCHAIN_ANALYSIS.md) for the `@rea` Ghidra analysis of `0_APPSBL` and `0_QSEE`.

## 1. Signed vs. Unsigned Boot Chain Policy

On the Linksys MR7500 (`IPQ6018`, Cybertan `divo`), early boot stages are **Qualcomm-signed and kept untouched as-is**:

| Partition | Container | Auth Status | Policy |
|---|---|---|---|
| `0:SBL1` (`mtd0`) | MBN + ELF32 @ `0x2800` | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:QSEE` (`mtd2`) | ELF64 (`TZ.WNS.5.1-00127`) | **Signed** (`sig_sz=0x100`, `cert_sz=0x3000`) | Keep untouched |
| `0:DEVCFG` (`mtd3`) | ELF64 | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:RPM` (`mtd4`) | ELF32 (Cortex-M3) | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:CDT` (`mtd5`) | Raw DDR config table | Metadata | Keep untouched |
| **`0:APPSBL` (`mtd7`)** | **MBN v6 ELF (`image_id=21`)** | **Unsigned** (`sig_sz=0`, `cert_sz=0`, **SHA-384 hash table only**) | **Upstream U-Boot target** |

`uboot/scripts/mkmbn_elf.py` implements the exact 48-byte MBN v6 header (`image_id=21`, `version=6`, `hash_tbl_sz = code_sz = num_ph * 48`, `sig_sz = cert_sz = 0`) followed by SHA-384 digests per program header, verified byte-for-byte against stock `0_APPSBL_uboot.bin`.

## 2. Stage 2A Features (Built & Verified Offline — Safe RAM-Boot)

Built from vanilla upstream `u-boot/u-boot` **`v2026.10`** (`5508406582f6f7120dce0c4b3059819a41788db2`):

* **Stock Linksys Feature Parity:**
  * Exact dual-boot environment (`boot_part=2`, `auto_recovery=yes`, `bootlimit=3`, `prikern=0xb80000`, `altkern=0x5d80000`, `kernsize=0x800000`, `imgsize=0x5200000`, `loadaddr=0x44000000`, `fdt_high=0x48500000`, `partbootargs`/`partbootargs2`, `bootpart1`/`bootpart2`, `flashimg`/`flashimg2`, `ipaddr=192.168.1.1`, `serverip=192.168.1.254`).
  * `smeminfo` (parses SMEM item `9`, prints all 20 `0:MIBIB` partitions; `smeminfo mtdparts` exports env).
  * `devinfo` (`load`, `show`, `get`, `apply` to set `ethaddr` & `serial#`).
  * `aq_phy_restart` (GPIO 77 active-low reset + C45 ID/FW probe at `mdio@90000` PHY 8).
* **Performance & Recovery Upgrades Beyond Stock:**
  * **ARM64 MMU + I/D-Cache + XPU TZ Carveout:** Only `memory@4a600000` (`tz`, 4 MiB) is marked `no-map` (`PTE_TYPE_FAULT`) in U-Boot's own DTB so Cortex-A53 speculative prefetches cannot fault TrustZone while U-Boot (`0x4a400000`) and SMEM (`0x4aa00000`) stay accessible.
  * **RFC 7440 Windowed TFTP:** `TFTP_WINDOWSIZE=4`, `TFTP_BLOCKSIZE=1468`, `TFTP_TSIZE=y` (3–4× faster than stock).
  * **Multi-mode Recovery:** `tftpsrv` (push-mode TFTP server), `tftp`, `tftpput`, `wget` (HTTP), USB 3.0 Host (`QUSB2`+`DWC3`+`xHCI`) with mass storage (`FAT`/`EXT4`) + USB Ethernet (`ASIX`/`AX88179`/`RTL8152`/`SMSC95XX`), serial `loadb`/`loads`, and 10-entry interactive ANSI `bootmenu`.
  * **Hardware Buttons & RGB LEDs:** Hold **Reset (GPIO 56)** → Amber LED + recovery `bootmenu`; hold **WPS (GPIO 37)** → Green LED + swap `boot_part` (`1 ↔ 2`); normal boot → Blue LED (`GPIO 29`), CSR8811 BT held in reset (`GPIO 34`).
  * **Modern FIT Support:** SHA-256 / SHA-384, GZIP / LZMA / ZSTD / LZ4, `CONFIG_SYS_BOOTM_LEN=64 MiB`, and mandatory `iminfo` integrity check before NAND erase.
* **Outputs:**
  * `build/u-boot.elf`
  * `build/u-boot-mr7500-mbn.elf` (MBN v6 SHA-384 wrapped, `entry=0x4a400000`, `hash@0x4a500000`)
  * `build/u-boot-mr7500-ramboot.itb` (AArch64 kernel-type FIT for safe RAM-booting)

## 3. Mandatory 3-Item Stage 2B / 3 Gate (Before Replacing `0:APPSBL` in Flash)

> [!CAUTION]
> **Do NOT flash `0:APPSBL` (`mtd7`) with Stage 2A.** All 3 gates below must be completed and UART-verified first:

1. **Port `qcom_qpic_nand` driver** (`QPIC v1.5.20` @ `0x079b0000` + `BAM` @ `0x07984000`, 3 FIFOs × 64 descs, BCH4 `0x210` codeword) for NAND boot, `devinfo` flash reads, and persistent `u_env`/`s_env` `saveenv`.
2. **Port `ipq6018_ppe_edma` driver** (`PPE` @ `0x3a000000` + `EDMA v1` @ `0x3ab00000` + `UNIPHY0/1` calibration + `QCA8075` PSGMII switch init) for native RJ45 recovery without a USB Ethernet dongle.
3. **Verify `0_QSEE` (`TZ.WNS.5.1-00127`) AArch32 vs. AArch64 handoff** (`PH[6]` @ `0x086020a8..0x086020b4` sets `SCR_EL3=0x25` / `SPSR_EL3=0x1d3` on cold boot; `EL1h` `0x1c5` exists at `0x08601164`).

## 4. Building & Safe RAM-Boot Test (DO NOT RUN WITHOUT APPROVAL)

```bash
bash uboot/scripts/build_uboot.sh
```

From the stock U-Boot prompt (after interrupting autoboot over UART `115200 8N1`):
```text
setenv serverip <TFTP_HOST_IP>
setenv ipaddr 192.168.1.91
tftpboot 0x44000000 u-boot-mr7500-ramboot.itb
bootm 0x44000000
```
