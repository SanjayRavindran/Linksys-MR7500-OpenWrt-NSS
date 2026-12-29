# Sources, Attributions, Licenses & Disclaimers

This repository contains upstream OpenWrt (`main` / Linux `6.18.68`) + self-hosted NSS `12.5` build patches, Device Tree (`.dts`) fixes, configuration overlays, upstream U-Boot (`v2026.10`) Stage 2A v3 patches, regression/CI test suites, clean-room reverse-engineering documentation, and host helper utilities for the **Linksys MR7500 (Hydra Pro 6E / IPQ6018 + QCN9074 + AQR114C)**.

**No proprietary or third-party non-redistributable binary firmware blobs are stored in or distributed by this Git repository.**

---

## 1. Upstream Open-Source & Community Sources

| Source / Project | Role in This Port | License | Upstream Link |
|---|---|---|---|
| **OpenWrt Project (`main` @ `adf5df19888d2f6a7a1bc450388e7718361efd3b`)** | Core build system, target scaffolding (`qualcommax/ipq60xx`), base Linux `6.18.68` patch queue, `wireless-regdb` | **GPL-2.0-only** | https://github.com/openwrt/openwrt |
| **Linux Kernel (`6.18.68`)** | Kernel core, `phylib`, `aquantia` PHY driver, `ath11k`, `dwc3`, `qcom-cpr4`, `ramoops`/`pstore`, IPQ6018 DTS | **GPL-2.0-only** (DTS also dual `GPL-2.0-or-later OR MIT`) | https://kernel.org |
| **U-Boot (`v2026.10` @ `5508406582f6f7120dce0c4b3059819a41788db2`)** | Upstream ARM64 bootloader base for Stage 2A v3 | **GPL-2.0-or-later** | https://github.com/u-boot/u-boot |
| **Self-hosted `openwrt/feeds/mr7500-nss/`** | `qca-ssdk`, `qca-nss-dp`, `qca-nss-drv`, `qca-nss-ecm`, `qca-nss-clients`, `qca-nss-cfi`, `qca-nss-crypto`, `qca-mcs`, `nss-ifb`, `qca-ssdk-shell`, `nss-firmware-ipq6018` stager | **ISC / BSD-3-Clause / GPL-2.0** | This repository (no external `qosmio` feed URLs) |
| **Legacy Archived Baseline (`Linksys-MR7500-NSS-Qosmio`)** | Previous `qosmio/openwrt-ipq` Linux `6.12.92` + NSS `12.5` baseline (frozen reference, Slot 1 fallback) | **GPL-2.0-only** | https://github.com/SanjayRavindran/Linksys-MR7500-NSS-Qosmio |
| **OpenWrt Wiki (Linksys MR7500)** | Initial hardware pinout, partition layout, UART header, and flash reference documentation | **CC BY-SA 4.0** | https://openwrt.org/toh/linksys/mr7500 |

---

## 2. Reverse Engineering & Verification Toolchain

Static reverse-engineering analysis ([`docs/MR7500_REA_BINARY_WORKFLOW_ANALYSIS.md`](docs/MR7500_REA_BINARY_WORKFLOW_ANALYSIS.md), [`docs/rea/`](docs/rea/)) was conducted in a clean-room educational/interoperability workflow using:

| Tool / Framework | Purpose | License | Reference |
|---|---|---|---|
| **`morluto/rea` (`rea-agents`)** | Multi-backend headless RE orchestration and entropy/string/symbol workflow | Open Source | https://github.com/morluto/rea |
| **NSA Ghidra (`12.1.4_PUBLIC`)** | Decompilation of ARM/ARMv7/ARM64 ELF/raw binaries (`qca-ssdk.ko`, `aq-fw-download`, `APPSBL`, `QSEE`, `RPM`) | **Apache-2.0** | https://github.com/NationalSecurityAgency/ghidra |
| **LLVM (`llvm-objdump`)** | Hexagon (`EM_QDSP6`) disassembly of internal IPQ6018 Wi-Fi DSP firmware | **Apache-2.0 WITH LLVM-exception** | https://llvm.org |
| **GNU Binutils & SquashFS Tools** | Disassembly, container parsing, and `unsquashfs` verification | **GPL-3.0-or-later / GPL-2.0+** | https://www.gnu.org/software/binutils/ |

---

## 3. Proprietary Firmware Reference & Non-Redistribution Policy

Certain runtime hardware components on the Linksys MR7500 require proprietary binary firmware distributed by hardware vendors / OEMs. **None of these binaries are committed to Git.**

### U-Boot / SoC Bootchain Blobs (Kept Untouched in Flash)
* `0:SBL1` (`mtd0`), `0:QSEE` (`mtd2`, `TZ.WNS.5.1-00127`), `0:DEVCFG` (`mtd3`), `0:RPM` (`mtd4`), `0:CDT` (`mtd5`): Qualcomm-signed/metadata early boot stages; remain untouched on the device and in private local backups.
* `0:APPSBL` (`mtd7`): Stock unsigned CBT U-Boot `2016.01` kept until U-Boot Stage 2B/3 gates pass. Upstream U-Boot `v2026.10` Stage 2A v3 itself embeds **zero proprietary blobs**.

### OpenWrt Runtime Blobs (Staged at Build Time / Fetched from Upstream Feeds)
* **Marvell / Aquantia `AQR114C.cld` (`v5.6.5 Cybertan Divo`, `393,218 B`, SHA-256 `32bc96c2...`):** Copyright Marvell Technology / Aquantia Corp. & Linksys/Belkin. Staged externally via `AQR_BLOB_SRC`.
* **Qualcomm NSS `12.5` (`qca-nss0-retail-12.5.bin`, `862,184 B`, `NSS.FW.12.5-210-CP.R`, SHA-256 `3c770896...`) & Inside Secure EIP-197 Microcode (`ifpp.bin`, `ipue.bin`, `ofpp.bin`, `opue.bin`):** Staged externally via `MR7500_NSS_FW_DIR`.
* **Qualcomm `ath11k` Wi-Fi Firmware (`IPQ6018` `WLAN.HK.2.5.0.1-03982`, `QCN9074` `0x290b8862`, BDFs):** Fetched at build time from upstream `linux-firmware` / OpenWrt feeds (`LICENSE.qcom`). Copyright Qualcomm Technologies, Inc.
* **Per-device Calibration (`cal-ahb-c000000.wifi.bin`, `cal-pci-0000:01:00.0.bin`):** Extracted at boot from `0:ART` (`mtd8`). Never redistribute.
* **Regulatory DB (`regulatory.db`):** Upstream `wireless-regdb` (ISC).

---

## 4. Disclaimers

* **Repository License:** Original patches, scripts, configuration overlays, tests, and documentation in this repository are provided under the **GNU General Public License v2.0 only (`GPL-2.0-only`)** (see [`LICENSE`](LICENSE)) to remain compatible with OpenWrt and the Linux kernel.
* **No Warranty & Hardware Risk:** Flashing custom firmware, altering U-Boot environments, or modifying flash partitions carries inherent risk of permanent hardware damage, bootloops, bricking, or data loss. Always maintain verified local backups of `0:ART`, `devinfo`, and boot partitions before flashing. All materials are provided **"AS IS"** without warranty of any kind; proceed strictly at your own risk.
* **LLM / AI-Assisted Development Notice:** Code, patches, DTS adjustments, analyses, automation scripts, and documentation were developed with AI coding assistance and empirically verified on physical MR7500 hardware.
* **Reverse-Engineering Scope & Trademarks:** All reverse-engineering analysis was performed strictly for interoperability, hardware bring-up, bug diagnosis, security study, and educational purposes. All trademarks belong to their respective owners.
