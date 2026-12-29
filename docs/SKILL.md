---
name: mr7500-nss-openwrt
description: >-
  Complete runbook, hardware specification, upstream OpenWrt 6.18.68 + self-hosted
  NSS 12.5 port, upstream U-Boot v2026.10 Stage 2A v3 RAM-boot workflow, blob
  inventory, AQR114C watchdog guardrails, and live validation procedures for the
  Linksys MR7500 (Hydra Pro 6E, IPQ6018).
---

# Linksys MR7500 (Hydra Pro 6E) — Upstream OpenWrt `6.18.68` + NSS `12.5` & U-Boot `v2026.10` Skill

> [!CAUTION]
> ### DISCLAIMER & LIMITATION OF LIABILITY
> **The author(s), contributors, and maintainers are NOT responsible for any bricked devices, damaged hardware, bootloops, destroyed flash partitions, lost calibration data, data loss, fire, voided warranties, or any other damages resulting from using, compiling, flashing, or modifying these files or instructions.**
> Always maintain verified local backups of all MTD partitions (especially `0:ART` and `devinfo`). **NEVER flash Stage 2A U-Boot to `0:APPSBL` (`mtd7`) and NEVER overwrite Slot 1 fallback.** **PROCEED STRICTLY AT YOUR OWN RISK.**

> [!NOTE]
> ### LLM / AI-ASSISTED DEVELOPMENT NOTICE
> Patches, DTS files, reverse-engineering analyses, scripts, and documentation were developed with AI coding assistance and empirically verified on physical MR7500 hardware via UART telemetry, `phytool`/`ethtool`, `iperf3`, Atorch GR2P-WS power monitoring, and regression testing.

---

## 1. Current Hardware & Access Topology (Updated 2026-12-29)

* **Primary Repo & Build Host (`192.168.1.15`, `ubuntu-gpu-docker`):**
  * Git repo: `/home/zero/Linksys-MR7500-OpenWrt-NSS` (`origin https://github.com/SanjayRavindran/Linksys-MR7500-OpenWrt-NSS.git`, branch `main`).
  * OpenWrt build tree: `/home/zero/openwrt-mr7500-upstream` (upstream `openwrt/openwrt` `adf5df1`, Linux `6.18.68`, dual outputs in `bin/targets/qualcommax/ipq60xx-profiles-nss/{router-mode,switch-ap-mode}/`).
  * U-Boot build tree: `/home/zero/u-boot-mr7500` (branch `mr7500-stage1` @ `e4ea9726` on `v2026.10` `55084065`).
  * Staged proprietary blobs (outside Git): `/home/zero/rea-projects/aqr114c/AQR114C.cld`, `/home/zero/rea-projects/mr7500-blobs/nss/{qca-nss0-retail-12.5.bin,ifpp.bin,ipue.bin,ofpp.bin,opue.bin}`.
  * Legacy archive: `SanjayRavindran/Linksys-MR7500-NSS-Qosmio` (tag `v2026.12-qosmio-6.12.92-final`).
* **UART & TFTP Host (`192.168.1.45`, `pi-4b`):**
  * UART0: `/dev/ttyAMA0` @ `115200 8N1`.
  * Persistent logs & TFTP dir: `/home/zero/mr7500-uart/` (`tftp/`, `tftp_server.py`, `ramboot_stage2a_v3.log`, `uboot_stage2a_v3_test.py`). Always log with `os.fsync()`.
* **Power Switch:** Atorch GR2P-WS (`switch.atorch_gr2p_ws_switch`, Home Assistant MCP `gr2pws_status` / `gr2pws_switch`) — `~9.99 W` steady idle, `35.0 °C`.
* **Test Peer (`192.168.1.107`, `h61`, user `zero`):** `iperf3` server; note onboard NIC is 1GbE `RTL8111` (`eno0`) — no 2.5GbE NIC detected as of 2026-12-29.
* **Live Router (`192.168.1.91`, `MR7500`, Switch + AP Mode):**
  * **Slot 2 (`boot_part=2`, Active):** Upstream OpenWrt `6.18.68` + NSS `12.5-210-CP.R` v3 (`switch-ap-mode`, SHA-256 `2b8cd35c...`, `57/57` artifact gates).
  * **Slot 1 (`mtd13`/`mtd14`, Fallback):** Untouched `6.12.92` + NSS `12.5`.
  * **`0:APPSBL` (`mtd7`):** Untouched stock CBT U-Boot `2016.01` (`boot_part_ready=3`, `auto_recovery=yes`).

---

## 2. Verified Baseline Specs & Daily-Use Health

* **SoC / CPU / RAM:** IPQ6018, 4× Cortex-A53 @ **`1.8 GHz` (`performance`, `qcom-cpr4` 6 OPPs)** — requires explicit `&apc_cpr { status = "okay"; };` in `openwrt/dts-nss/ipq6018-mr7500.dts` because `ipq6018-512m.dtsi` re-includes `ipq6018.dtsi`! `MemTotal: 416,444 kB` (`q6_region=0x3700000`, `ramoops: 0x100000@0x4e200000`, `/sys/fs/pstore/` mounted).
* **5GbE WAN (`dp5-syn` / `wan`):** `AQR114C-B0` (`MDIO 8`, C45 `USXGMII`), loads `/lib/firmware/marvell/AQR114C.cld` (`v5.6.5 Cybertan Divo`, SHA-256 `32bc96c2...`). Async watchdog `0986` (`30:0x0020`/`30:0xc886`), `phy_device_reset()` GPIO 77 fallback, 100 ms LED blink stretch (`0xc06f`).
* **Switch & Wi-Fi 6E:** QCA8075 (`lan1..lan4`, `PSGMII`) + `wan` + `phy0/1/2-ap0` bridged in `br-lan` (`192.168.1.91/24`, DHCP `ignore=1`). `ath11k` native host path (`IPQ6018` `WLAN.HK.2.5.0.1-03982` 5G HE80 Ch 36 / 2.4G HE40 Ch 6; `QCN9074` `0x290b8862` 6G HE160 Ch 37), `ce_irq_lock` patch `990`.
* **NSS `12.5` & IRQs:** `NSS.FW.12.5-210-CP.R` (`extra_pbuf_core0=3100672`, `rps_bitmap=0xf`, `auto_scale=1`, `0` N2H drops); `mr7500-irq-tune` pins all `18/18` monitored NSS empty-buf and QCN9074 PCIe MSIs (`bhi`, `mhi`, `ce0..ce5`, `DP_EXT_IRQ`) off CPU 0 (`aff=2, 4, 8`).
* **Thermals, Watchdog, Logs, BT, LEDs:** 7× TSENS `57–60 °C`, `/dev/watchdog0` running (`timeout=30`), `mr7500-persist-log` + `mr7500-log-watch` (`/root/boot-logs/`), CSR8811 held in reset (GPIO 34, `blsp1_uart2` disabled), 14/14 LEDs mapped (10/10 PHY `offloaded=1`).
* **U-Boot `v2026.10` Stage 2A v3:** `f14bc289...` (`780,724 B` FIT @ `0x42000000`), live RAM-boot verified: `mdio@90000` C22 (`0x004dd0b1`) + C45 (`0x31c31c22`), `aq_phy_restart`, `usb@8a00000` xHCI (`qcom,select-utmi-as-pipe-clk;` + `usb0_pipe_clk_src` mux to `P_XO`), LEDs, buttons, SMEM v4.

---

## 3. Build & Verification Commands

```bash
# 1. Static CI (30/30 gates)
bash scripts/ci_test.sh

# 2. Dual-profile OpenWrt 6.18.68 + NSS 12.5 build (+ 56/57 artifact gates)
AQR_BLOB_SRC=/home/zero/rea-projects/aqr114c/AQR114C.cld \
MR7500_NSS_FW_DIR=/home/zero/rea-projects/mr7500-blobs/nss \
  bash openwrt/scripts/build_openwrt.sh --mode nss --profile all

# 3. U-Boot v2026.10 Stage 2A v3 build (ALWAYS export patch from mr7500-stage1 FIRST!)
cd /home/zero/u-boot-mr7500
git format-patch -1 mr7500-stage1 --stdout > /home/zero/Linksys-MR7500-OpenWrt-NSS/uboot/patches/0001-ipq6018-linksys-mr7500-add-Stage-2A-upstream-U-Boot-.patch
bash /home/zero/Linksys-MR7500-OpenWrt-NSS/uboot/scripts/build_uboot.sh

# 4. Live 14-point regression suite
python3 tests/test_mr7500_validation.py --host 192.168.1.91 --user root
```

---

## 4. Critical Guardrails (Do Not Regress)

1. **DTS Include & CPRv4:** Keep `ipq6018-mp5496.dtsi` before `ipq6018-512m.dtsi` **AND** keep explicit `&apc_cpr { status = "okay"; };` in `openwrt/dts-nss/ipq6018-mr7500.dts` (enforced by `validate_artifacts.sh`).
2. **AQR114C NVMEM Guard:** Never re-add `nvmem-cells = <&aqr_fw>`; `mtd9` holds OEM `v5.4.B`. Never hold `phydev->lock` during FW reload, never return `< 0` from `aqr107_read_status()`, and never add a permanent `AQR_FW_RELOAD_MAX_FAILS` cap.
3. **Dual-Slot & U-Boot Flash Safety:** Always check `fw_printenv -n boot_part` == `2` before flashing Slot 2 via `sysupgrade -s` (NO `-n` unless intentionally wiping config). Never overwrite Slot 1 (`mtd13`/`mtd14`) or flash Stage 2A U-Boot to `0:APPSBL` (`mtd7`).
4. **Dropbear & Stock U-Boot Quirks:** Dropbear lacks `sftp-server` (stream `sysupgrade.bin` over SSH stdin `cat > /tmp/sysupgrade.bin`). Stock CBT U-Boot uses `tftp` (not `tftpboot`) and takes ~15–22s after `Hit any key` before printing `IPQ6018# `. Pace UART writes in `<= 32` B chunks (20 ms delay).
5. **U-Boot `build_uboot.sh` Patch Sync:** `build_uboot.sh` checks out `UPSTREAM_PIN` (`55084065`) and applies `uboot/patches/0001-*.patch`; always export `git format-patch -1 mr7500-stage1` before running it. In U-Boot CLI, `mdio` parses devad as hex (`0x1e.0x20`, not `30.0x20`).
6. **Git Hygiene:** Zero binary blobs (`.bin`, `.cld`, `.itb`, `.img`, `.elf`, `.ko`, `.o`, `.ubi`), zero Windows `file://` URIs, zero secrets/PATs, and zero `qosmio` URLs in `openwrt/feeds/mr7500-nss` or `openwrt/scripts`.
7. **Known External Note (2026-12-29):** `192.168.1.107` (`h61`) only exposes its 1GbE `RTL8111` NIC, and `wan` currently links at `10Mb/s Full` (likely WoL/powered-off peer). Re-run 2.5GbE `iperf3` on `wan` once a live 2.5GbE peer is attached.
8. **Pending Roadmap:** U-Boot Stage 2B (`qcom_qpic_nand`), Stage 2C (`ipq6018_ppe_edma`), Stage 3 (`0_QSEE` AArch64 cold-boot handoff verification).

---

## 5. Blob Summary (Outside Git)

* **U-Boot / Bootchain:** `0:SBL1`, `0:QSEE` (`TZ.WNS.5.1-00127`), `0:DEVCFG`, `0:RPM`, `0:CDT` (signed/metadata, untouched); `0:APPSBL` (stock CBT U-Boot `2016.01`, kept until Stage 2B/3). Upstream U-Boot `v2026.10` Stage 2A v3 uses **0 blobs**.
* **OpenWrt Runtime (`/lib/firmware/`):** `marvell/AQR114C.cld` (`v5.6.5`), `qca-nss0-retail.bin` (`NSS.FW.12.5-210-CP.R`), EIP-197 (`ifpp`/`ipue`/`ofpp`/`opue.bin`), `IPQ6018` (`q6_fw`/`m3_fw`/`board-2.bin`/`cal-ahb`), `QCN9074` (`amss`/`m3`/`board-2.bin`/`cal-pci`), `regulatory.db`.
