# Linksys MR7500 — Upstream OpenWrt (`6.18+`) + Qualcomm NSS 12.5

Self-maintained Linksys MR7500 (Hydra Pro 6E, IPQ6018) OpenWrt repository built directly on vanilla `openwrt/openwrt` `main` (without relying on `qosmio/openwrt-ipq`), pairing upstream Linux with Qualcomm NSS 12.5 hardware offload, complete `@rea` hardware/firmware documentation, and open-source Wi-Fi BDFs.

> [!NOTE]
> The previous `qosmio/openwrt-ipq` (`Linux 6.12.92` + NSS `12.5`) baseline has been frozen and archived at [`SanjayRavindran/Linksys-MR7500-NSS-Qosmio`](https://github.com/SanjayRavindran/Linksys-MR7500-NSS-Qosmio) (tag `v2026.12-qosmio-6.12.92-final`).

## Roadmap & Baseline Docs
- [Upstream OpenWrt + NSS 12.5 Migration & `@rea` Plan](docs/UPSTREAM_OPENWRT_NSS_MIGRATION_PLAN.md)
- [AQR114C 5GbE Root Cause & Fix (2026-12-14)](docs/AQR114C_ROOT_CAUSE_AND_FIX_20261214.md)
