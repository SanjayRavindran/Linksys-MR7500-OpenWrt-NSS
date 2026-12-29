# Linksys MR7500 (Hydra Pro 6E) Hardware Test & Validation Results

> [!CAUTION]
> Provided strictly **"AS IS"** without warranty. Always keep verified backups of `0:ART` and `devinfo`.

## 2026-12-29 — Upstream OpenWrt `6.18.68` + Self-Hosted NSS `12.5` (v3) & U-Boot `v2026.10` Stage 2A v3

**Target:** `192.168.1.91` (`MR7500`, Slot 2 `boot_part=2`; Slot 1 `6.12.92` fallback untouched; `0:APPSBL` untouched)
**Build Host:** `192.168.1.15` (`ubuntu-gpu-docker`) | **UART Host:** `192.168.1.45` (`pi-4b`, `/dev/ttyAMA0` `115200 8N1`) | **Power Meter:** Atorch GR2P-WS (`switch.atorch_gr2p_ws_switch`)

### Verified Artifact Checksums (`2026-12-29`)

| Artifact | Size | Validation | SHA-256 |
|---|---:|---|---|
| OpenWrt `6.18.68` NSS `12.5` `switch-ap-mode` sysupgrade *(LIVE Slot 2)* | `17,551,624 B` | **57/57 PASS** | `2b8cd35c737a0fe65973afd5c94ddafccb15643486d1c8b483f3b019163e0bb0` |
| OpenWrt `6.18.68` NSS `12.5` `switch-ap-mode` factory | — | Built w/ above | `c9f233b49ce54046cf2fbfdac353fb57cc8b386e129a8b14c022901f0548ffd4` |
| OpenWrt `6.18.68` NSS `12.5` `router-mode` sysupgrade | `17,551,624 B` | **56/56 PASS** | `a35e8d1409fef93540353ddb06248ead7a832b8f1df1bb019f012714570c1656` |
| OpenWrt `6.18.68` NSS `12.5` `router-mode` factory | — | Built w/ above | `9813b6f80b909e64aed45472fbe331edc2e7155cb546a4fbc7aaaec69adbfdcf` |
| U-Boot `v2026.10` Stage 2A v3 RAM-boot FIT (`0x42000000`) | `780,724 B` | **UART PASS** | `f14bc2899498965d443fa5579288afcf2ad7fe721a1eb6510394806c7cc29d4d` |
| U-Boot `v2026.10` Stage 2A v3 MBN v6 ELF | `820,056 B` | `mkmbn_elf.py` PASS | `b894df44dde1313a9455c7aaec1512f8b37006aaa5f27ffe7d77adc6fe9b7929` |
| U-Boot `v2026.10` Stage 2A v3 ELF | — | Clean build | `bded5f5034a74c56056b8dd73d13c04410a2f6abd97e37c77bf1b2e1b76c3241` |

### OpenWrt `6.18.68` + NSS `12.5` Live Hardware Results
* **CPUfreq / CPRv4:** `qcom-cpr4 b018000.power-controller: thread 0 initialized with 6 OPPs`; **`1800000` kHz (`1.8 GHz`)**, governor `performance` (fixed by explicitly re-enabling `&apc_cpr` after `ipq6018-512m.dtsi` re-included `ipq6018.dtsi`).
* **RAM & Crash Store:** `MemTotal: 416,444 kB` (+30 MiB recovered vs earlier `q6_region` overlap), `ramoops: 0x100000@0x4e200000` registered, `/sys/fs/pstore/` mounted, `mr7500-persist-log` & `mr7500-log-watch` running.
* **Clean Shutdown:** Full UART shutdown log captured **0 `WARNING`**, **0 `stuck at`**, **0 `Call trace`** (`CLK_IS_CRITICAL` on `gcc_sleep_clk_src` in patch `0980`).
* **IRQ Affinity:** All **18/18** monitored NSS empty-buf and QCN9074 PCIe MSI IRQs (`bhi`, `mhi`, `ce0..ce5`, `DP_EXT_IRQ`) pinned off CPU 0 (`aff=2, 4, 8`).
* **NSS `12.5` & Wi-Fi 6E:** `NSS.FW.12.5-210-CP.R` loaded with `extra_pbuf_core0=3100672`, `n2h_queue_drops=0`; `ath11k` `IPQ6018` (`WLAN.HK.2.5.0.1-03982`) and `QCN9074` (`0x290b8862`) all 3 radios UP (`5G` HE80 Ch 36, `2.4G` HE40 Ch 6, `6G` HE160 Ch 37).
* **Throughput, Power & Thermals:** `lan3` 1GbE `iperf3 -P 4 -t 10` (`MR7500 <-> .107`): TX **945 / 940 Mbps**, RX **940 / 935 Mbps** (0 retrans, 0 errors); Atorch GR2P-WS `238.49 V`, `0.085 A`, **`9.99 W`**, `35.0 °C`; 7× TSENS `57–60 °C`.
* **14-Point Regression Suite:** `TC-01, 03, 05, 06, 07, 08, 09, 10, 11, 12, 13, 14` **PASS**; `TC-02` PASS after updating `"6.12"` check to also accept `"6.18"` (`1800 MHz`, `performance`, 4 cores); `TC-04` shows `Link=True, FW=0x0506, 4:0xc441=0x0008, led0=0xc06f, hb=0x003b->0x003d, DT=fs_only, LED=['1','1']` (`Speed=10` only because the currently-attached peer on `wan` links at 10M; `192.168.1.107` only exposes its 1GbE `RTL8111`).
* **Services & LEDs:** `uhttpd` (LuCI HTTP 403 login prompt `<title>MR7500 | Overview</title>`), `dropbear`, `dnsmasq` (DHCP `ignore=1` in AP mode), `sysntpd`, `/dev/watchdog0` running (`timeout=30`), all **14/14** LEDs mapped (`10/10` PHY LEDs `offloaded=1`).

### U-Boot `v2026.10` Stage 2A v3 Live RAM-Boot Results (`pi-4b:/home/zero/mr7500-uart/ramboot_stage2a_v3.log`)
* **TFTP & Boot:** `780,724 B` (532 blocks), FIT SHA-256 OK, Load/Entry `0x42000000`, `MR7500> ` prompt, clean `reset` back to Slot 2.
* **MDIO C22 + C45:** `mdio@90000` probed cleanly (zero `-16` `-EBUSY`); QCA8075 `0x004dd0b1`, AQR114C `0x31c31c22`; `aq_phy_restart` GPIO 77 reset + readback OK.
* **USB 3.0 / DWC3 xHCI:** `usb start` → `USB XHCI 1.10`, `Bus usb@8a00000: 1 USB Device(s) found` (zero `-110` `-ETIMEDOUT`).
* **LEDs / Buttons / SMEM / Env:** `system-blue on`, `usb-blue/system-red/system-green off`; `wps`/`reset off`; `smeminfo` v4 (20 partitions); `loadaddr=48000000`, `ramdisk_addr_r=46000000`, `fdt_addr_r=4e400000`.

---

## Earlier Baseline Results (Legacy `6.12.92` + NSS `12.5`)

**Device:** Linksys MR7500 v1 (`divo`, Qualcomm IPQ6018, AQR114C 5GbE WAN, QCN9074 6GHz)  
**Firmware:** Custom OpenWrt 24.10 (Linux 6.12.92 + Qualcomm NSS 12.5)  
**Date:** November 9, 2026  

---

## 1. Multi-Gigabit WAN Speed Test (2.5 Gbps Line Rate)

* **Physical Link:** Synopsys XGMAC + Marvell/Aquantia AQR114C-B0 PHY over USXGMII (`switch_mac_mode1 = <0xd>`).
* **In-Band Signaling:** Clause 37 auto-negotiation enabled in PHYXS register `4:0xc441 = 0x0008` (bit 3).
* **Test Topology:** 10GbE / 2.5GbE PC (`192.168.1.80`) <---> MR7500 WAN (`192.168.1.91`).

### Forward Direction: PC -> Router WAN
```text
Connecting to host 192.168.1.91, port 5201
[  4] local 192.168.1.80 port 24467 connected to 192.168.1.91 port 5201
[ ID] Interval           Transfer     Bitrate
[  4]   0.00-10.00  sec  2.71 GBytes  2.32 Gbits/sec                  sender
[  4]   0.00-10.00  sec  2.71 GBytes  2.32 Gbits/sec                  receiver
iperf Done.
```

### Reverse Direction: Router WAN -> PC
```text
Connecting to host 192.168.1.91, port 5201
Reverse mode, remote host 192.168.1.91 is sending
[  4] local 192.168.1.80 port 24472 connected to 192.168.1.91 port 5201
[ ID] Interval           Transfer     Bitrate         Retr
[  4]   0.00-10.01  sec  2.77 GBytes  2.37 Gbits/sec    0            sender
[  4]   0.00-10.01  sec  2.76 GBytes  2.37 Gbits/sec                  receiver
iperf Done.
```
* **Summary:** Sustained **2.32 Gbps Upload** and **2.37 Gbps Download** with **0 retransmissions**.

---

## 2. USB 3.0 Storage Port Verification

* **Host Controller:** Qualcomm DWC3 mapped to Synopsys xHCI USB 3.0 Host (`xhci-hcd.1.auto`).
* **VBUS Regulator:** `reg_usb_vbus` driven by GPIO 25.
* **Test Device:** 4GB USB 3.0 Flash Drive plugged into Type-A port.

### Kernel Telemetry (`dmesg`):
```text
[   27.324638] usb 2-1: new SuperSpeed USB device number 2 using xhci-hcd
[   27.346420] usb-storage 2-1:1.0: USB Mass Storage device detected
[   27.347012] scsi host0: usb-storage 2-1:1.0
[   29.249685] sd 0:0:0:1: [sdb] 7744512 512-byte logical blocks: (3.97 GB/3.69 GiB)
[   29.254647] sd 0:0:0:1: [sdb] Write Protect is off
[   29.355825]  sdb: sdb1
[   29.356121] sd 0:0:0:1: [sdb] Attached SCSI removable disk
```

### Partition & Raw Sector I/O:
* Recognized as block device `/dev/sdb` (3.97 GB) and partition `/dev/sdb1`.
* Raw block read of sector 0 verified valid FAT16 partition boot record (`MSWIN4.1 / FAT16`).
* Automatic LED trigger: `blue:usb` LED lit up on device insertion (`[usbport]`).

---

## 3. Bluetooth Subsystem (CSR8811) Control Verification

* **Hardware:** Cambridge Silicon Radio CSR8811 (BLE 4.1) on UART 2 (`/dev/ttyMSM1`) @ 115200 baud.
* **Power / Reset Line:** GPIO 34 (Linux 6.12 `gpio546`).

### Power Cycle & State Verification:
```text
=== STEP 1: ENABLING BLUETOOTH HARDWARE ===
Bluetooth power GPIO 546 value: 1 (POWER ON)

=== STEP 2: PROBING CSR8x11 ON /dev/ttyMSM1 ===
[+] Writing BCSP sync packet to /dev/ttyMSM1...
[+] Writing HCI Reset packet to /dev/ttyMSM1...

=== STEP 3: TURNING BLUETOOTH HARDWARE OFF ===
Bluetooth power GPIO 546 value: 0 (POWER OFF / HELD IN RESET)
Bluetooth GPIO unexported successfully.
```
* **Result:** Bluetooth hardware power-on, probe, and shutdown verified. Holding GPIO 34 low eliminates ~50–80 mW idle power draw and prevents 2.4 GHz RF co-existence noise.

---

## 4. LAN Routing, DNS Resolution, & Internet Reachability

### Ping from Router to Internet IPv4 & IPv6:
```text
PING 1.1.1.1 (1.1.1.1): 56 data bytes
64 bytes from 1.1.1.1: seq=0 ttl=58 time=16.947 ms
64 bytes from 1.1.1.1: seq=1 ttl=58 time=17.351 ms
--- 1.1.1.1 ping statistics ---
2 packets transmitted, 2 packets received, 0% packet loss

PING 2606:4700:4700::1111 (2606:4700:4700::1111): 56 data bytes
64 bytes from 2606:4700:4700::1111: seq=0 ttl=58 time=16.810 ms
64 bytes from 2606:4700:4700::1111: seq=1 ttl=58 time=16.503 ms
--- 2606:4700:4700::1111 ping statistics ---
2 packets transmitted, 2 packets received, 0% packet loss
```

### Ping from LAN Client (`10.143.1.17`) to Internet through MR7500:
```text
PING 8.8.8.8 (8.8.8.8) 56(84) bytes of data.
64 bytes from 8.8.8.8: icmp_seq=1 ttl=117 time=18.4 ms
64 bytes from 8.8.8.8: icmp_seq=2 ttl=117 time=18.1 ms
64 bytes from 8.8.8.8: icmp_seq=3 ttl=117 time=18.3 ms
--- 8.8.8.8 ping statistics ---
3 packets transmitted, 3 received, 0% packet loss, time 2003ms
```

### DNS Resolution through `10.143.1.1`:
```text
Server:   10.143.1.1
Address:  10.143.1.1#53

Name:     google.com
Address:  142.250.183.174
Address:  2404:6800:4007:836::200e
```

---

## 5. Wi-Fi 6E & Host Data Path Fix

* **Issue Resolved:** Closed-source NSS wifili driver suffered from packet buffer starvation (`rx_desc_no_pb: 321531`).
* **Fix Applied:** Configured `ath11k nss_offload=0 frame_mode=0` in `/etc/modules.d/ath11k`.
* **Verification:**
  * `phy0-ap0` (5 GHz): RX packets flowing, **0 dropped**, **0 errors**.
  * `phy1-ap0` (2.4 GHz): RX packets flowing, **0 dropped**, **0 errors**.
  * `phy2-ap0` (6 GHz): RX packets flowing, **0 dropped**, **0 errors**.
  * Qualcomm NSS ECM continues to accelerate all routed/NAT packets between `br-lan` and `wan` at wire speed.

---

## 6. Switch+AP Dual-Slot L2 Throughput & PSGMII Verification (`Patch 0008`)

```mermaid
flowchart LR
    WIN["Workstation (192.168.1.83)"] <--> SW["2.5GbE Switch"]
    SW <-- "wan (2500M USXGMII)" --> MR["MR7500 (192.168.1.91, PPE Hardware Switch)"]
    MR <-- "lan3 (1000M PSGMII)" --> PI["Raspberry Pi 4B (192.168.1.45)"]
```

* **4-Stream TCP (`192.168.1.83 -> 192.168.1.45`):** **`943.46 Mbps`** (`1,180.96 MB` / `10.01s`).
* **4-Stream TCP (`192.168.1.45 -> 192.168.1.83`):** **`948.53 Mbps`** (`1,186.03 MB` / `10.00s`).
* **Latency & Errors:** IPv4 ping `10/10` `<1 ms`, IPv6 ping `5/5` `<1 ms`, Gateway `0.223 ms` avg; `0` RX/TX errors, `0` drops, `0` carrier flaps across `wan`, `lan3`, and Pi `eth0`; MR7500 load `0.00 0.03 0.02`.
