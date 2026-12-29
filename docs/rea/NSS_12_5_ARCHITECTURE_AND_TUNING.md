# Linksys MR7500 — NSS 12.5 (`NSS.FW.12.5-210-CP.R`) `@rea` Analysis & Tuning Specification

**Date:** 2026-12-29
**Scope:** Offline static analysis of Qualcomm NSS firmware `12.5` vs stock `11.5`, EIP-197 crypto microcode, and host kernel driver ABI (`qca-nss-drv.ko`, `qca-nss-dp.ko`, `qca-ssdk.ko`) for the **Linksys MR7500 (IPQ6018 / Cypress)**.

## 1. Firmware Inventory & REA Evidence Ledger

| Artifact | Size | SHA-256 | Entropy | REA Evidence ID | Notes |
|---|---:|---|---:|---|---|
| `qca-nss0-retail-12.5.bin` (`retail_router0.bin`) | `862,184 B` | `3c7708960681859a24d964895dff166f2336de8ccaae4ba9e7e39f272561ccee` | `5.4327` | `ev_90646fd25901c1d17104be6c851c01c6df81c3db38075a5be45d6d189b9599c5` | **Latest IPQ6018 NSS FW:** `?Version: NSS.FW.12.5-210-CP.R` (`QCA_Networking_2024.SPF_12.5/ED1/IPQ6018.ATH.12.5`, `AU_LINUX_QSDK_NHSS.QSDK.12.5_TARGET_ALL.12.5.2783.2875.xml`). Raw flat UBICOM32 image loaded to `0x40000000`. |
| `qca-nss0-stock-11.5.bin` | `847,556 B` | `3d01d8856fd3a61741080c6b5d0f660be2aebe70d59c1da127846d1cab7a3c89` | `5.4145` | `ev_c24bc3d69b5e50a4abb388100d77010df13cb62b18dce4d98227e54aa684baa3` | Stock MR7500 `NSS.FW.11.5-555-CP.R`. |
| `ifpp.bin` | `12,272 B` | `a420599255a35196c5c73f23ea2e892ab83b3675a8ca5b894c63ed711c456aac` | `5.5023` | `ev_55f33e7496f22b1181767fbd762ed7b5a3e5537d66c5f9b83f5afc103e6cb5ab` | EIP-197 Input Flow Parser microcode (identical Stock vs 12.5). |
| `ipue.bin` | `6,116 B` | `ee25a17e009e53a91f3e0a573149e7d4eaf55250859a2ec998ef333e7a0b26cc` | `5.0334` | `ev_bcefbbfaf543a35a71f3c0489c2b4568137bd9276b5a9280572db91a25cb5c90` | EIP-197 Input Pull-up microcode. |
| `ofpp.bin` | `6,128 B` | `4f295aa2c13cf09441cc8828aef7e8a903972695c095145976b640fc45b012b2` | `4.1133` | `ev_e6ddb77b26b063a4ada8ce9d9e03667199e773e473364da1949541f1de9f13e5` | EIP-197 Output Flow Parser microcode. |
| `opue.bin` | `4,068 B` | `39d19b323161e0def2aa8ac166d691e61ff43ddf337bfd4426c83318daf01ed9` | `2.4762` | `ev_677de86af18923803bdb8c641edf1d0eea118cbc3b03b07dbc2a1d9dab6589a2` | EIP-197 Output Pull-up microcode. |
| `qca-nss-drv.ko` (6.12 ref) | `8,049,824 B` | `deb52f19b507601b342359e1eb6337d7ec167258fba75e8b4eeb7eecdbd84687` | — | `ev_268318543aaac9377469cd48c2374082a9b5f6844bc0e196f1657059fab5aa27` | `depends=qca-nss-dp,qca-ssdk`, `Dual BSD/GPL`. |
| `qca-nss-dp.ko` (6.12 ref) | `468,816 B` | `42ee7d93322b5b10dcc45a6d379279328da4bbabda7557e00cf756924bb33a2d` | — | `ev_36cbbee4bd3f8bcdcd6ee3597fe06f55555ee75c73fc23fb072dd72470857528` | `depends=qca-ssdk`, `Dual BSD/GPL`. |
| `qca-ssdk.ko` (6.12 ref) | `8,023,464 B` | `49b257ddbc3fae7d4d9947bc7f8e8584a0cd7d5251018bf6964f72e40b368007` | — | `ev_1f77110b136a8f91d001fc5763f3dc8ec0f0394eb4d74e45d620b175762a6075` | `depends=` (root switch driver), `Dual BSD/GPL`. |

> **Version confirmation:** Qualcomm CodeLinaro `NHSS.QSDK.13.1.r1/r2` tags on `nss-drv.git` point to the same driver commit `d5ee67b` (and `6aa14c78`) as `12.5`. `BIN-NSS.FW.12.5-210-CP.R` (`QCA_Networking_2024.SPF_12.5/ED1/IPQ6018.ATH.12.5`) is the final retail NSS firmware for IPQ6018 (`CP` = Cypress).

## 2. `11.5-555-CP.R` vs `12.5-210-CP.R` Binary Comparison

| Field | `11.5-555-CP.R` | `12.5-210-CP.R` |
|---|---|---|
| Size | `847,556 B` (`0xceec4`) | `862,184 B` (`0xd27e8`) |
| Reset vector (`0x00..0x0f`) | `0xc8000000`, `0xd6e00009`, `0x9526`, `0x400cd8e0` | `0xc8000000`, `0xd6e00009`, `0x9526`, `0x400d10a0` |
| `"jmdc"` marker (`0x20`) | `0x63646d6a`, ptr `0x40315900` | `0x63646d6a`, ptr `0x40319220` |
| Low-entropy BSS/zero run | offset `720,896`, len `114,688 B` | offset `737,280`, len `110,592 B` |
| Version string offset | `0xce...` | `0xd2240` (`?Version: NSS.FW.12.5-210-CP.R`) |
| Added strings in `12.5` | — | UBI32 crash/trap register dumps (`DR_0..7`, `IR_0..3`, `Trap [%x] on CHIP ID %x IFETCH %x`, `PC %p`, `PPC %p`, `Thread %d:`). |
| Ring & DMA descriptors | Identical | 20 `edma_ring_*`, 3 `crypto_eip197_*`, 5 `ipsec_eip197_*`, `nss_if_mem_map_inst`. |

### Embedded EDMA & EIP-197 Descriptor Names (`12.5-210-CP.R`, offset `0xd10ea..0xd18e2`)
- **EDMA RX/Fill:** `edma_ring_rx_generic`, `edma_ring_rx_qos`, `edma_ring_rx_loopback`, `edma_ring_rx_word_align`, `edma_ring_rx_fill_generic`, `edma_ring_rx_fill_loopback`.
- **EDMA TX/TXCMPL:** `edma_ring_tx_generic`, `edma_ring_tx_port1..port6`, `edma_ring_txcmpl_generic`, `edma_ring_txcmpl_port1..port6`.
- **EIP-197 Crypto / IPsec:** `crypto_eip197_dma_in`, `crypto_eip197_dma_out`, `crypto_eip197_hwtoken`, `ipsec_eip197_dma_inner_{cmd,res}`, `ipsec_eip197_dma_outer_{cmd,res}`, `ipsec_eip197_dma_redir`.
- **Memory map:** `nss_if_mem_map_inst` (`0xd18e2`).

## 3. Optimal Single-Core IPQ6018 Tuning Parameters

1. **Single UBI32 Core (`nss0` only @ `0x39000000`, DDR `0x40000000..0x41000000`):**
   - Do **NOT** configure phantom Core 1 IRQs or `*_core1` sysctls.
   - `nss_hal_pvt.c` reset masks: `NSS_CORE_GCC_RESET_1 = 0x20`, `NSS_CORE_GCC_RESET_2 = 0x17`, `NSS0_H2N_INTR_BASE = 13`.
   - `nss_hal_pvt.c` frequency table supports `NSS_FREQ_187` (`187.2 MHz`), `NSS_FREQ_748` (`748.8 MHz`), `NSS_FREQ_1497` (`1497.6 MHz`), and `NSS_FREQ_1689` (`1689.6 MHz` if DTS requests it — fallback is `1497.6 MHz` if `nss_core0_clk` rejects `1689.6 MHz`). Stick to **`1497.6 MHz` max** for guaranteed silicon stability (`dev.nss.clock.auto_scale=1`).
2. **N2H / Pbuf Tuning for 512 MB DDR3L (applied independently of `ath11k nss_offload=0`!):**
   - Because `qca-nss-pbuf.init` exits early when `ath11k.nss_offload=0`, our repo MUST apply these directly in `etc/init.d/mr7500-irq-tune` / `etc/sysctl.d/99-mr7500-nss.conf`:
     - `dev.nss.clock.auto_scale=1`
     - `dev.nss.n2hcfg.extra_pbuf_core0=3100000` (bytes, ~3.0 MiB extra payload pool for wired/NAT bursts)
     - `dev.nss.n2hcfg.n2h_high_water_core0=30624`
     - `dev.nss.n2hcfg.n2h_queue_limit_core0=256`
     - `dev.nss.rps.enable=1`
     - `dev.nss.rps.hash_bitmap=0xf` (spread across all 4 Cortex-A53 cores `CPU 0..3`)
3. **IPQ6018-Only IRQ Pinning (zero phantom Core 1):**
   - `nss_queue0` → CPU 0 (`1`), `nss_queue1` → CPU 1 (`2`), `nss_queue2` → CPU 2 (`4`), `nss_queue3` → CPU 3 (`8`)
   - `nss_empty_buf_sos` → CPU 2 (`4`), `nss_empty_buf_queue` → CPU 3 (`8`) (kept OFF CPU 0)
   - `GIC-0 ce[0-9]` (`ath11k_ahb`) → CPU 1 (`2`)
   - `QCN9074` PCIe MSI `ce1..3` → CPUs 1–3 (`2`, `4`, `8`)
4. **Switch / PHY Optimizations:**
   - `qca-ssdk`: `MAC_MODE_PSGMII` (`0x00`) on `lan1..lan4` (`QCA8075`), `IPGT=0x70` (`MAC_CTRL0 = 0xb00e6070`) on GMAC0..3, `003-aquantia-avoid-fw-upload-collision-and-unsafe-reset.patch` (`phy_reset = NULL`, defer HW init if `30:0x0020 == 0x0000/0xffff`).
   - `aquantia`: FS load of `/lib/firmware/marvell/AQR114C.cld` (`v5.6.5`), never `nvmem-cells = <&aqr_fw>`.
   - CPU governor: `performance` @ `1.8 GHz` (`1800000` kHz).
