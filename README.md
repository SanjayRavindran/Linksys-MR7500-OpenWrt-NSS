# Linksys MR7500 — Upstream OpenWrt (`main` / Linux `6.18.68` + NSS `12.5`) & Upstream U-Boot (`v2026.10`)

Self-maintained repository rebasing the **Linksys MR7500 (Hydra Pro 6E, IPQ6018 + QCN9074 + AQR114C)** directly onto vanilla upstream **`openwrt/openwrt` `main`** (Linux **`6.18.68`**) with a **self-hosted Qualcomm NSS `12.5` feed** and vanilla upstream **`u-boot/u-boot` `v2026.10`**, keeping only the Qualcomm-signed boot stages and vendor ASIC/DSP microcode blobs untouched and **outside Git**.

> [!CAUTION]
> ### DISCLAIMER & LIMITATION OF LIABILITY
> **The author(s), contributors, and maintainers of this repository are NOT responsible for any bricked devices, damaged hardware, bootloops, destroyed flash partitions, lost calibration data, data loss, fire, voided warranties, or any other damages or failures resulting from using, compiling, flashing, or modifying the code, device trees, patches, configurations, or instructions provided here.**
> Always maintain verified local backups of all MTD partitions (especially `0:ART` and `devinfo`) before flashing. **NEVER flash Stage 2A U-Boot to `0:APPSBL` (`mtd7`).** **PROCEED STRICTLY AT YOUR OWN RISK.**

> [!NOTE]
> ### LLM / AI-ASSISTED DEVELOPMENT & CLEAN-ROOM NOTICE
> This repository's patches, DTS adjustments, clean-room reverse-engineering analyses, automation scripts, and documentation were developed with AI coding assistants and empirically verified on physical MR7500 hardware via UART telemetry, `phytool`/`ethtool`, `iperf3`, Atorch GR2P-WS power telemetry, and automated regression tests. All reverse-engineering analysis was conducted strictly for interoperability, hardware bring-up, bug diagnosis, and educational purposes. Trademarks belong to their respective owners.

> [!NOTE]
> The previous `qosmio/openwrt-ipq` (`Linux 6.12.92` + NSS `12.5`) baseline is frozen and archived at [`SanjayRavindran/Linksys-MR7500-NSS-Qosmio`](https://github.com/SanjayRavindran/Linksys-MR7500-NSS-Qosmio) (tag `v2026.12-qosmio-6.12.92-final`).

---

## Status Summary (2026-12-29)

| Component | Baseline | Live Verification Status |
|---|---|---|
| **OpenWrt (`switch-ap-mode`)** | Upstream `openwrt/openwrt` `main` (`adf5df1`) + Linux `6.18.68` + Self-hosted NSS `12.5-210-CP.R` | **LIVE on Slot 2** (`57/57` artifact gates, `1.8 GHz` CPRv4, `416 MiB` RAM, `ramoops`/`pstore`, `18/18` IRQs pinned off CPU 0, `~9.99 W` idle, `57–60 °C`) |
| **OpenWrt (`router-mode`)** | Same baseline (`10.143.1.1/24` LAN, WAN DHCP) | **Built & Validated** (`56/56` artifact gates) |
| **U-Boot Stage 2A v3** | Upstream `u-boot/u-boot` `v2026.10` (`55084065`) | **RAM-boot Verified** over UART (`mdio@90000` C22 `0x004dd0b1` + C45 `0x31c31c22`, `aq_phy_restart`, `usb@8a00000` xHCI, LEDs/buttons/SMEM). **NOT flashed to `0:APPSBL`.** |
| **Slot 1 Fallback** | Legacy `6.12.92` + NSS `12.5` (`mtd13`/`mtd14`) | **Untouched fallback** |

---

## Repository Layout

* `openwrt/` — Upstream `openwrt/openwrt` `main` (Linux `6.18.68`) + Self-hosted NSS `12.5`:
  * `UPSTREAM_PIN` — Pinned upstream commit (`adf5df19888d2f6a7a1bc450388e7718361efd3b`).
  * `feeds/mr7500-nss/` — Self-hosted NSS `12.5` feed (`qca-ssdk`, `qca-nss-dp`, `qca-nss-drv`, `qca-nss-ecm`, `qca-nss-clients`, `qca-nss-cfi`, `qca-nss-crypto`, `qca-mcs`, `nss-ifb`, `qca-ssdk-shell`, `nss-firmware-ipq6018` build-time stager). **Zero `qosmio` URLs.**
  * `dts-nss/ipq6018-mr7500.dts` — Production NSS `12.5` DTS (`ipq6018-mp5496.dtsi` before `ipq6018-512m.dtsi`, explicit `&apc_cpr { status = "okay"; }`, `psgmii`, `max-speed = <5000>`, no `aqr_fw` NVMEM cell, `bt-reset` GPIO 34 hog, no `nss_macsec0`).
  * `patches/0001`–`0004` — Mainline + AQR114C + `ath11k` patches (`0001` DTS fixes, `0002` MDIO/USXGMII hardening `0982`–`0985`, `0003` async AQR114C FW watchdog & 100 ms LED blink stretch `0986`, `0004` `ath11k_ahb` `ce_irq_lock` `990`).
  * `patches-nss/` — 12 NSS/kernel patches including `0980-clk-qcom-gcc-ipq6018-add-uniphy-clk-name-fallbacks.patch` (UNIPHY/Port 5 GCC `.name` fallbacks + `CLK_IS_CRITICAL` on `gcc_sleep_clk_src`).
  * `config/` — `mr7500_upstream_nss_diffconfig`, `mr7500_upstream_diffconfig`, `ipq60xx_nss_kernel_config_fragment`, and `profiles/switch-ap/`.
  * `files/` & `files-nss/` — Rootfs overlay (`mr7500-irq-tune` with full NSS + QCN9074 PCIe MSI pinning, `mr7500-persist-log`, `mr7500-log-watch`, `10-wan-aqr`, `99-mr7500-defaults`).
  * `scripts/build_openwrt.sh` & `scripts/validate_artifacts.sh` — Reproducible builds and 56/57-gate binary verification (including `apc_cpr`, `q6_region=0x3700000`, `ramoops.ko`, AQR114C watchdog symbols, and `qca-ssdk` deferral).
* `uboot/` — Upstream `u-boot/u-boot` **`v2026.10`** Stage 2A v3 ARM64 port (RAM-boot FIT @ `0x42000000`, MBN v6 SHA-384 wrapper, `mdio@90000` C22+C45, `dwc3` USB xHCI w/ UTMI pipe clock, LEDs/buttons, `smeminfo`, `devinfo`, `aq_phy_restart`). See [`uboot/README.md`](uboot/README.md).
* `scripts/ci_test.sh` — 30-gate static CI suite (zero blobs/secrets/URLs, DTS/watchdog guardrails, patch hygiene, `mkmbn_elf.py` self-test).
* `tests/test_mr7500_validation.py` — 14-point live hardware regression suite (compatible with Linux `6.12` & `6.18`, BusyBox `ip`, and upstream `ath11k`).
* `docs/` — Migration roadmap, AQR114C root-cause report, hardware test results, REA analyses, licenses, and runbook skill.

---

## Proprietary Binary Blobs (NOT Stored in Git)

All proprietary vendor firmware and signed boot partitions remain **outside Git**. Only metadata and SHA-256 checksums are tracked.

### Table 1: U-Boot / SoC Bootchain Blobs (`0:SBL1` .. `0:APPSBL`)

| Partition / Component | Size | Auth / Signing | Origin | Policy |
|---|---|---|---|---|
| `0:SBL1` (`mtd0`) | `1.5 MiB` (partition) | **Qualcomm-signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Linksys/QTI stock flash | Keep untouched |
| `0:QSEE` (`mtd2`) | `3.5 MiB` (partition) | **Qualcomm-signed** (`TZ.WNS.5.1-00127`, `sig_sz=0x100`, `cert_sz=0x3000`) | Linksys/QTI stock flash | Keep untouched |
| `0:DEVCFG` (`mtd3`) | `512 KiB` (partition) | **Qualcomm-signed** (`sig_sz=0x100`, `cert_sz=0x1800`) | Linksys/QTI stock flash | Keep untouched |
| `0:RPM` (`mtd4`) | `512 KiB` (partition) | **Qualcomm-signed** (Cortex-M3, `sig_sz=0x100`, `cert_sz=0x1800`) | Linksys/QTI stock flash | Keep untouched |
| `0:CDT` (`mtd5`) | `512 KiB` (partition) | DDR config table metadata | Linksys/QTI stock flash | Keep untouched |
| `0:APPSBL` (`mtd7`) | `1.5 MiB` (partition) | **Unsigned** MBN v6 SHA-384 hash table only | Stock CBT U-Boot `2016.01` | Kept for now (Stage 2A RAM-boot only until Stage 2B/3 gates pass) |
| **Upstream U-Boot `v2026.10` Stage 2A v3** | `780,724 B` (`.itb`) | Open-source (`GPL-2.0+`), **0 proprietary blobs** | Built from `uboot/` | Verified via RAM-boot only |

### Table 2: OpenWrt `6.18.68` + NSS `12.5` Runtime Blobs (`/lib/firmware/`)

| Path in Rootfs | Size (Bytes) | Version | SHA-256 | Origin / Staging | Purpose |
|---|---:|---|---|---|---|
| `/lib/firmware/marvell/AQR114C.cld` | `393,218` | `v5.6.5 Cybertan Divo` | `32bc96c20351d7981d2d905b843899834e6dd620844218d6f3e1ecb9691745f3` | Staged at build time (`AQR_BLOB_SRC`) from OEM FW | AQR114C-B0 5GbE WAN PHY firmware |
| `/lib/firmware/qca-nss0-retail.bin` (`qca-nss0.bin` symlink) | `862,184` | `NSS.FW.12.5-210-CP.R` | `3c7708960681859a24d964895dff166f2336de8ccaae4ba9e7e39f272561ccee` | Staged at build time (`MR7500_NSS_FW_DIR`) | IPQ6018 NSS packet-processing core FW |
| `/lib/firmware/ifpp.bin` | `12,272` | EIP-197 microcode | `a420599255a35196c5c73f23ea2e892ab83b3675a8ca5b894c63ed711c456aac` | Staged at build time (`MR7500_NSS_FW_DIR`) | EIP-197 inline crypto engine |
| `/lib/firmware/ipue.bin` | `6,116` | EIP-197 microcode | `ee25a17e009e53a91f3e0a573149e7d4eaf55250859a2ec998ef333e7a0b26cc` | Staged at build time (`MR7500_NSS_FW_DIR`) | EIP-197 inline crypto engine |
| `/lib/firmware/ofpp.bin` | `6,128` | EIP-197 microcode | `4f295aa2c13cf09441cc8828aef7e8a903972695c095145976b640fc45b012b2` | Staged at build time (`MR7500_NSS_FW_DIR`) | EIP-197 inline crypto engine |
| `/lib/firmware/opue.bin` | `4,068` | EIP-197 microcode | `39d19b323161e0def2aa8ac166d691e61ff43ddf337bfd4426c83318daf01ed9` | Staged at build time (`MR7500_NSS_FW_DIR`) | EIP-197 inline crypto engine |
| `/lib/firmware/IPQ6018/{q6_fw.*,m3_fw.*}` | `~3.9 MiB` total | `WLAN.HK.2.5.0.1-03982` (`0x25008f8e`) | Per OpenWrt `ath11k-firmware` | Upstream `linux-firmware` / OpenWrt feed | IPQ6018 2.4G/5G Wi-Fi DSP + M3 FW |
| `/lib/firmware/ath11k/IPQ6018/hw1.0/board-2.bin` | `65,644` | Upstream BDF | `ad73d9c6c42761b94d9b286e1809a53db4f39dc1ae80c83998fbb506587e2500` | Upstream `ath11k-firmware` | IPQ6018 board data file |
| `/lib/firmware/ath11k/IPQ6018/hw1.0/cal-ahb-c000000.wifi.bin` | `65,536` | Per-device ART | Device-unique | Extracted at boot from `0:ART` (`mtd8`) | IPQ6018 RF calibration |
| `/lib/firmware/ath11k/QCN9074/hw1.0/amss.bin` | `4,227,408` | `fw_version 0x290b8862` | `063b6adbc9fc66143a828d03b92ac16c2619d02507a945e663ce331cc1128608` | Upstream `ath11k-firmware` | QCN9074 6GHz Wi-Fi 6E main FW |
| `/lib/firmware/ath11k/QCN9074/hw1.0/m3.bin` | `340,108` | `fw_version 0x290b8862` | `3cf2cff8b014986edfd45c595f9702096157e8148d36b51f9a8f71e6c5fb37ba` | Upstream `ath11k-firmware` | QCN9074 6GHz M3 FW |
| `/lib/firmware/ath11k/QCN9074/hw1.0/board-2.bin` | `131,180` | Upstream BDF | `549b5547960ff69690c40030cadf847adb86c34cf815a7c8c9846baf529d2584` | Upstream `ath11k-firmware` | QCN9074 6GHz board data file |
| `/lib/firmware/ath11k/QCN9074/hw1.0/cal-pci-0000:01:00.0.bin` | `131,072` | Per-device ART | Device-unique | Extracted at boot from `0:ART` (`mtd8`) | QCN9074 6GHz RF calibration |
| `/lib/firmware/regulatory.db` | `6,332` | Upstream `wireless-regdb` | `c682b8e0f2f61385929586409f092638ba84dd795503d220be15b5c3d16dd75d` | OpenWrt `wireless-regdb` | Wi-Fi regulatory domain database |

> Note: `0:ETHPHYFW` (`mtd9`) holds the factory OEM `AQR114C` `v5.4.B` firmware and is intentionally **ignored** (DTS omits `nvmem-cells = <&aqr_fw>`) so Linux loads `v5.6.5` from `/lib/firmware/marvell/AQR114C.cld`.

---

## Quick Build

```bash
# Static CI verification (30/30 gates)
bash scripts/ci_test.sh

# Upstream OpenWrt 6.18.68 + Self-Hosted NSS 12.5 (requires external staged blobs)
AQR_BLOB_SRC=/path/to/AQR114C.cld \
MR7500_NSS_FW_DIR=/path/to/mr7500-blobs/nss \
  bash openwrt/scripts/build_openwrt.sh --mode nss --profile all

# Upstream U-Boot v2026.10 Stage 2A v3 (RAM-boot FIT + MBN v6 ELF)
bash uboot/scripts/build_uboot.sh
```

See [`SOURCES_AND_LICENSES.md`](SOURCES_AND_LICENSES.md) for full licensing (`GPL-2.0-only`), upstream attributions, and non-redistribution policies.
