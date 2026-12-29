# Linksys MR7500 — Stock U-Boot (`0_APPSBL`) & TrustZone (`0_QSEE`) `@rea` Analysis

**Date:** 2026-12-29
**Scope:** Offline Ghidra & AArch64 disassembly analysis of stock `0_APPSBL_uboot.bin` and `0_QSEE_trustzone.bin` for upstream U-Boot `v2026.10` Stage 2 planning.

## 1. Evidence Ledger

| Target | SHA-256 | Architecture | Key REA Evidence IDs |
|---|---|---|---|
| `0_APPSBL_uboot.bin` | `09a5922723940f8a9b2aa10b8a997d9f22e9863b581c80416fa13cd9efadc947` | ELF32 ARMv7 @ `0x4a400000` (568 KiB mapped, 1,386 procs, 2,913 strings) | `ev_3a3a5f8b...` (overview), `ev_7f47a836...` (`boot_part`), `ev_817fd914...` (`auto_recovery`), `ev_649cdfa1...` (`qpic`), `ev_1ec30279...` (`uniphy`), `ev_6f568c30...` (`aquantia`), `ev_c001d293...` (`FUN_4a426e04`), `ev_7ddcf3cb...` (`FUN_4a4094f4`), `ev_01308011...` (`FUN_4a441f50`), `ev_9cf072f6...` (`FUN_4a4346d8`) |
| `0_QSEE_trustzone.bin` | `f182a3bb3ad10f88460470e8098d5a6cf8d435fe122ad99140a70f2f3771baf4` | ELF64 AArch64 @ `0x4a600000` + IMEM `PH[6]` @ `0x08601000` | `ev_429e520f...` (`nss_imem_dbg`), `ev_b2d9871e...` (`FUN_4a667648`), `ev_eaf482f9...` (entry `ldr x9,#8; br x9` → `0x08601000`), `ev_8b6f7fe1...` (xref `0x4a6677d0`) |

## 2. Stock U-Boot (`0_APPSBL`) Exact Default Environment (`0x4a460c40..0x4a461000`)

```text
bootargs=console=ttyMSM0,115200n8
bootcmd=if test $auto_recovery = no; then bootipq; elif test $boot_part = 1; then run bootpart1; else run bootpart2; fi
bootdelay=2
baudrate=115200
auto_recovery=yes
boot_part=2
bootpart1=setenv bootargs $partbootargs && nand read $loadaddr $prikern $kernsize && bootm $loadaddr
bootpart2=setenv bootargs $partbootargs2 && nand read $loadaddr $altkern $kernsize && bootm $loadaddr
partbootargs=init=/sbin/init rootfstype=squashfs ubi.mtd=rootfs root=mtd:squashfs rootwait
partbootargs2=init=/sbin/init rootfstype=squashfs ubi.mtd=alt_rootfs root=mtd:squashfs rootwait
loadaddr=44000000
prikern=b80000
altkern=5d80000
kernsize=800000
imgsize=5200000
flashimg=tftp $loadaddr $image && nand erase $prikern $imgsize && nand write $loadaddr $prikern $filesize
flashimg2=tftp $loadaddr $image && nand erase $altkern $imgsize && nand write $loadaddr $altkern $filesize
```

## 3. Decompiled Hardware Init Sequences

1. **QPIC NAND (`FUN_4a4346d8` @ `0x4a4346d8`):**
   - Compatible: `qcom,qpic-nand.1.5.20` (`QPIC_BAM` = `0x07984000`).
   - Configures 3 BAM FIFOs (`pipe 0` write, `pipe 1` read, `pipe 2` cmd), **64 descriptors (`0x40`) each**.
   - ECC codeword selection: **4-bit BCH = `0x210` (528 B)** per 512 B step (matches Hynix `H27S4G8F2EDA-BC` `nand-ecc-strength = <4>`), 8-bit BCH = `0x214` (532 B).
2. **UNIPHY Calibration Poll (`FUN_4a441f50` @ `0x4a441f50`):**
   - Polls `*(uint32_t *)(uniphy_idx * 0x10000 + 0x07a001e0) & 0x80` up to 100 iterations × 1 ms; prints `"uniphy callibration time out!\n"` on failure.
3. **Linksys Dual-Boot State Machine (`FUN_4a426e04` & `FUN_4a4094f4`):**
   - Reads `boot_part`, `boot_part_ready`, and `auto_recovery` from `u_env` (`mtd10`) / `s_env` (`mtd11`).
   - If `auto_recovery=yes`, enforces alternating/fallback boot via `setenv boot_part %d; saveenv`.
4. **AQR114C Reset (`0x4a471466..0x4a4714c9`):**
   - Reads `aquantia_port` and `aquantia_gpio` from `/ess-switch` DT node; toggles reset GPIO and logs `"Restart Aquantia phy"`.

## 4. Critical `0_QSEE` (`PH[6]` @ `0x08601000`) & Upstream U-Boot `v2026.10` Blockers

### A. `0:APPSBL` AArch32 vs AArch64 Handoff (`0x086020a4..0x086020dc`)
- Entry at `0x4a600000` jumps directly to IMEM `0x08601000`.
- `0x086020a8..0x086020b4`: sets `SCR_EL3 = 0x25` (`NS=1, RW=0` → **AArch32!**) and `SPSR_EL3 = 0x1d3` (**SVC32**), `HCR_EL2 |= (1 << 31)`, then `eret` to `elr_el3` when the branch condition at `0x086020a4` is non-zero.
- `0x08601160..0x08601168`: sets `SPSR_EL3 = 0x1c5` (**AArch64 EL1h**) on the alternate/warm-boot path.
- **Implication:** Flashing an `ELF64` AArch64 U-Boot directly to `0:APPSBL` is **NOT proven safe** until either `0_SBL1` ELF64 acceptance is verified via UART/RAM-boot or an ARMv7 (`ELF32`) U-Boot / trampoline is used. Keep Stage 1 safe as RAM-boot FIT (`u-boot-mr7500-ramboot.itb`)!

### B. Missing QPIC NAND Driver in Upstream U-Boot `v2026.10`
- Checked `/home/zero/u-boot-mr7500/drivers/mtd/nand/raw/`: **NO `qcom`/`qpic`/`bam` NAND driver exists** in vanilla U-Boot `v2026.10` (and no `qcom`/`ipq` PPE/EDMA switch driver other than `essedma.c` for IPQ4019).
- Building Stage 2 QPIC NAND support therefore requires **porting a minimal `qcom_qpic_nand` driver** (e.g., from Linux `drivers/mtd/nand/raw/qcom_nandc.c` or OpenWrt/CodeLinaro U-Boot) rather than merely flipping a Kconfig flag.

### C. QSEE `nss_imem_dbg` Carveout (`FUN_4a667648`)
- Reserves a `0x30038`-byte region tagged `"nss_imem_dbg"` (`0x30000` payload at `DAT_4a6d0b38 + 0x2000`) plus `0x838`-byte region at `+0x32038` for NSS crash/IMEM telemetry across Secure World.
