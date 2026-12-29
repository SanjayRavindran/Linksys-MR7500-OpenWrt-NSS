# Linksys MR7500 — Upstream OpenWrt (`main` / Linux `6.18+`) & Upstream U-Boot (`v2026.10`)

Self-maintained repository rebasing the **Linksys MR7500 (Hydra Pro 6E, IPQ6018)** directly onto vanilla upstream **`openwrt/openwrt` `main`** (Linux `6.18+`, mainline `QCOM_PPE`/`QCOM_EDMA` first, Qualcomm NSS `12.5` next) and upstream **`u-boot/u-boot` `v2026.10`**, keeping only the Qualcomm-signed boot stages and ASIC/DSP microcode blobs untouched.

> [!NOTE]
> The previous `qosmio/openwrt-ipq` (`Linux 6.12.92` + NSS `12.5`) baseline is frozen and archived at [`SanjayRavindran/Linksys-MR7500-NSS-Qosmio`](https://github.com/SanjayRavindran/Linksys-MR7500-NSS-Qosmio) (tag `v2026.12-qosmio-6.12.92-final`).

## Repository Layout

* `openwrt/` — Vanilla upstream `openwrt/openwrt` `main` (Linux `6.18`) rebase:
  * `UPSTREAM_PIN` — Pinned upstream commit (`adf5df19888d2f6a7a1bc450388e7718361efd3b`).
  * `patches/0001`–`0004` — Clean patch stack:
    * `0001` — DTS fixes (`psgmii` for QCA8075, drop `nvmem-cells = <&aqr_fw>` so `/lib/firmware/marvell/AQR114C.cld` `v5.6.5` loads, disable broken CSR8811 `blsp1_uart2` + `bt-reset` GPIO 34 hog, fix `green:wan` LED, dual-slot-safe `IMAGE_SIZE := 83968k`).
    * `0002` — Kernel `0982` (C45 MDIO reset wait), `0983` (hardened AQR114C USXGMII C37 AN), `0984` (`phy_attach_direct` / `phy_probe` serialization), `0985` (`NETREG_REGISTERED` LED guard).
    * `0003` — Kernel `0986` (async `system_unbound_wq` AQR114C FW watchdog monitoring `30:0x0020`/`30:0xc886`, GPIO 77 `phy_device_reset()` fallback, unbounded steady-state `300s` retries, 100 ms LED blink stretch + rule restore).
    * `0004` — `mac80211` `ath11k` `990` (`ce_irq_lock` `spin_lock_irqsave` serialization of `CE_HOST_IE_1/2/3`).
  * `config/` — `mr7500_upstream_diffconfig` and `profiles/switch-ap/` overlay (`192.168.1.91/24`, DHCP off).
  * `files/` — Rootfs overlay (`mr7500-irq-tune`, `mr7500-persist-log`, `mr7500-log-watch`, `10-wan-aqr`, `99-mr7500-defaults`, `rc.local`, `switch_mode`).
  * `scripts/build_openwrt.sh` & `scripts/validate_artifacts.sh` — Reproducible build + mandatory binary verification gates.
* `uboot/` — Upstream `u-boot/u-boot` **`v2026.10`** Stage 1 ARM64 port (UART3, IPQ6018 GCC/TLMM, PS_HOLD, reserved-memory map, MBN v6 SHA-384 wrapper, RAM-boot FIT builder). See [`uboot/README.md`](uboot/README.md).
* `scripts/ci_test.sh` — Static CI suite (zero blobs/secrets, DTS & watchdog guardrails, patch checks, `mkmbn_elf.py` self-test).
* `docs/` — Migration roadmap, AQR114C root-cause report, REA hardware/firmware analyses, and test matrix.

## Quick Build

```bash
# Static CI verification
bash scripts/ci_test.sh

# Upstream OpenWrt 6.18 (requires AQR114C.cld v5.6.5 outside git; set AQR_BLOB_SRC)
AQR_BLOB_SRC=/path/to/AQR114C.cld bash openwrt/scripts/build_openwrt.sh --profile all

# Upstream U-Boot v2026.10 Stage 1 (RAM-boot FIT + MBN v6 ELF)
bash uboot/scripts/build_uboot.sh
```

## Signed Blobs & Next Steps

* **Untouched blobs:** Qualcomm-signed boot stages (`0:SBL1`, `0:QSEE`, `0:DEVCFG`, `0:RPM`, `0:CDT`), NSS firmware (`qca-nss0-retail-12.5.bin`), Wi-Fi radio firmware (`IPQ6018/{q6_fw,m3_fw}`, `QCN9074/{amss,m3}`), EIP-197 microcode, and `AQR114C.cld` are kept untouched as-is.
* **OpenWrt follow-up:** Once the vanilla upstream `6.18` baseline is hardware-tested and verified on both slots, layer our self-hosted `feeds/mr7500-nss/` (NSS `12.5` + `qca-ssdk` + `qca-nss-dp` + `ath11k_nss`) on top per [`docs/UPSTREAM_OPENWRT_NSS_MIGRATION_PLAN.md`](docs/UPSTREAM_OPENWRT_NSS_MIGRATION_PLAN.md).
* **U-Boot follow-up:** Stage 2 adds QPIC NAND (`qcom_nandc`), SMEM partition parsing, `u_env`/`s_env` dual-boot logic, and IPQ6018 PPE/QCA8075 Ethernet before replacing `0:APPSBL`.
