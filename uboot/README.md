# Linksys MR7500 — Upstream U-Boot (`v2026.10`, ARM64)

## 1. Signed vs. Unsigned Boot Chain Policy

On the Linksys MR7500 (`IPQ6018`, Cybertan `divo`), the early boot stages are **Qualcomm-signed and kept untouched as-is**:

| Partition | Container | Auth Status | Policy |
|---|---|---|---|
| `0:SBL1` (`mtd0`) | MBN + ELF32 @ `0x2800` | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:QSEE` (`mtd2`) | ELF64 (`TZ.WNS.5.1-00127`) | **Signed** (`sig_sz=0x100`, `cert_sz=0x3000`) | Keep untouched |
| `0:DEVCFG` (`mtd3`) | ELF64 | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:RPM` (`mtd4`) | ELF32 (Cortex-M3) | **Signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Keep untouched |
| `0:CDT` (`mtd5`) | Raw DDR config table | Metadata | Keep untouched |
| **`0:APPSBL` (`mtd7`)** | **MBN v6 ELF (`image_id=21`)** | **Unsigned** (`sig_sz=0`, `cert_sz=0`, **SHA-384 hash table only**) | **Upstream U-Boot target** |

`uboot/scripts/mkmbn_elf.py` implements the exact 48-byte MBN v6 header (`image_id=21`, `version=6`, `hash_tbl_sz = code_sz = num_ph * 48`, `sig_sz = cert_sz = 0`) followed by SHA-384 digests per program header, and was verified **100% byte-for-byte identical** against the stock `0_APPSBL_uboot.bin` hash segment (`0x1000..0x1120`, `288` bytes).

## 2. Architecture & Stage 1 / Stage 2 Roadmap

Static analysis of `0_QSEE_trustzone.bin` (`TZ.WNS.5.1-00127`) shows both AArch32 (`SCR_EL3=0x25`, `SPSR_EL3=0x1d3`) and AArch64 (`SPSR_EL3=0x1c5` EL1h) paths; stock `0:APPSBL` is `ELF32` (`EM_ARM`), while upstream U-Boot `v2026.10` (`CONFIG_ARCH_SNAPDRAGON`) is **native AArch64 (`ELF64`)**.

* **Stage 1 (Built & Verified Offline):**
  * Upstream `u-boot/u-boot` **`v2026.10`** (`5508406582f6f7120dce0c4b3059819a41788db2`).
  * Minimal IPQ6018 GCC clock driver (`clock-ipq6018.c`: `BLSP1_UART3`, `BLSP1_AHB`, `QPIC`).
  * Minimal IPQ6018 TLMM pinctrl driver (`pinctrl-ipq6018.c`: `uart3`, `mdc`/`mdio`, `pwm03..33`).
  * Linksys MR7500 Stage 1 DTS (`ipq6018-linksys-mr7500.dts` + `-u-boot.dtsi` with verified 512 MiB DRAM & reserved regions, `qcom,pshold` reset).
  * `u-boot-mr7500-mbn.elf` (MBN v6 SHA-384 wrapped, `entry=0x4a400000`, `hash@0x4a500000`).
  * `u-boot-mr7500-ramboot.itb` (AArch64 kernel-type FIT for safe RAM-booting from stock U-Boot without touching flash).
* **Stage 2 (Required Before Replacing `0:APPSBL` in Flash):**
  * QPIC NAND driver (`qcom_nandc`) + SMEM partition table parsing.
  * `u_env` (`mtd10`) / `s_env` (`mtd11`) dual-slot `boot_part` & `auto_recovery` support.
  * IPQ6018 PPE / QCA8075 Ethernet driver for TFTP recovery.
  * Verification of whether `0:QSEE` (`TZ.WNS.5.1-00127`) boots an `ELF64` `0:APPSBL` directly (if QSEE enforces `ELF32`, keep stock `0:APPSBL` as a chainloader or port 32-bit wrapper).

## 3. Building

```bash
bash uboot/scripts/build_uboot.sh
```

## 4. Safe RAM-Boot Test Procedure (DO NOT RUN WITHOUT APPROVAL)

> [!CAUTION]
> **Do NOT flash `0:APPSBL` (`mtd7`) with Stage 1.** Stage 1 has no NAND or Ethernet drivers yet. Only test via volatile RAM-boot (`tftpboot` + `bootm`) over UART (`115200 8N1`).

From the stock U-Boot prompt (after interrupting autoboot):
```text
setenv serverip <TFTP_HOST_IP>
setenv ipaddr 192.168.1.91
tftpboot 0x44000000 u-boot-mr7500-ramboot.itb
bootm 0x44000000
```
Stock U-Boot will invoke `Jumping to AARCH64 kernel via monitor`, booting upstream U-Boot `v2026.10` strictly in RAM until the next power cycle or `reset`.
