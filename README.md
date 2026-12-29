# OpenWrt for the Orange Pi R2S (SpacemiT K1 / Ky X1, RISC-V)

A **from-source, mainline-kernel** OpenWrt target for the **Orange Pi R2S** (forked from
[`dgshue/OpenWrt-RISC`](https://github.com/dgshue/OpenWrt-RISC), which pioneered the SpacemiT K1
OpenWrt target for the Orange Pi RV2). Both the **Orange Pi R2S** and **Orange Pi RV2** are
supported under `target/linux/spacemit` without breaking RV2 support.

Upstream OpenWrt has **no SpacemiT K1 target**. This repo provides `target/linux/spacemit` on top
of OpenWrt `main`'s Linux **6.18.71**, carrying mainline backports for the K1 board device trees,
PCIe host controller, PCIe/combo/USB2 PHYs, and SDHCI/RTC fixes so the R2S builds a clean,
reproducible image from source — not a vendor blob.

> **Status:**
> - **Orange Pi R2S (`xunlong_orangepi-r2s`):** full kernel (`6.18.71`), DTB, and 4-port eMMC
>   images (`kmod-r8169` + K1 PCIe/PHY/EEPROM/DWC3 backports) **build cleanly from source** —
>   **pending on-board flash & boot validation**. See
>   [docs/orangepi-r2s-port-plan.md](docs/orangepi-r2s-port-plan.md) and [STATUS.md](STATUS.md).
> - **Orange Pi RV2 (`xunlong_orangepi-rv2`):** preserved intact (previously hardware-validated on
>   RV2 with dual-GbE, microSD rootfs, AP6256 Wi-Fi, and LuCI).

---

## Hardware (Orange Pi R2S)

| | |
|---|---|
| Board | Orange Pi R2S (2 GB / 4 GB / 8 GB LPDDR4X) |
| SoC | SpacemiT K1 (a.k.a. Ky "X1"), 8× RISC-V `rv64imafdcv`, `rv64gc` userland |
| Ethernet (1GbE) | 2× 1000BASE-T — native SpacemiT K1 EMAC (`k1_emac`) + Motorcomm YT8531 PHY (`0x4f51e91b`), factory MACs via I²C2 ONIE EEPROM |
| Ethernet (2.5GbE) | 2× 2.5GBASE-T — Realtek RTL8125B over PCIe Gen2 x1 (`pcie-spacemit-k1` + `r8169` + `r8169-firmware`) |
| Storage | Onboard 8 GB (7.28 GiB) eMMC (`d4281000`, `mmcblk2`); **no SPI-NOR flash**; 10-pin TF transfer mezzanine only (no edge microSD slot) |
| USB | 1× USB 3.0 host (`spacemit,k1-dwc3` + K1 USB2/combo PHYs, VBUS on GPIO 126); 1× USB 2.0 (DFU/Fastboot flashing) |
| Wi-Fi | None onboard (RV2 AP6256 SDIO/Wi-Fi configs are isolated to RV2 via `board_name`) |
| Console | Serial **UART0**, `ttyS0` @ **115200 8N1** (3-pin 3.3 V TTL header) |
| Bootloader | U-Boot + OpenSBI on **onboard eMMC** (`mmcblk2boot0` holds `bootinfo_emmc.bin` + `FSBL.bin`; `mmcblk2` sectors 1280/2048 hold `fw_dynamic.itb` + `u-boot.itb`); boots via `/extlinux/extlinux.conf` |

---

## What's enabled / what still needs hardware validation

**Built in for Orange Pi R2S (build-verified on Linux 6.18.71):**
- SMP (8 harts), CCU clocks, reset controller, pinctrl, GPIO, PDMA, 8250 UART0 serial console
- SpacemiT P1 PMIC (`i2c8`), regulators, and RTC
- Onboard 8-bit HS400 eMMC (`sdhci-of-k1`)
- Dual native 1GbE (`k1_emac` + Motorcomm YT8531 PHY) + I²C2 AT24 EEPROM / ONIE TLV factory MACs
- Dual PCIe Gen2 x1 root complexes (`pcie-spacemit-k1` + `phy-k1-pcie`) + dual Realtek RTL8125B 2.5GbE (`kmod-r8169` + `r8169-firmware`)
- USB 3.0 host (`dwc3-generic-plat` + `phy-k1-usb2` + `phy-k1-pcie` combo PHY + `xhci-plat-hcd`)
- 2-partition MBR eMMC image starting at **16 MiB (sector 32768)** with `extlinux/extlinux.conf` (plus `boot.scr` fallback)

**Pending hardware validation on the R2S:**
- Serial boot, rootfs mount, and `extlinux.conf` handoff from the board's existing U-Boot
- Physical chassis port-to-interface mapping (`eth0`–`eth3`) — provisional `02_network` puts all four ports in `br-lan` (`192.168.1.1`) so any port is reachable on first boot; WAN/LAN roles will be finalized once physical port order is mapped on hardware
- PCIe link training (Gen2 x1) and throughput/stability on both RTL8125B 2.5GbE ports
- ONIE EEPROM MAC address assignment on `eth0`/`eth1`
- USB 3.0 host enumeration and cold/warm reboot behavior

---

## Build from source

OpenWrt **must not be built as root.** Use a normal user on a Debian/Ubuntu host (WSL2 Debian
works well).

```sh
# 1. Build deps (Debian/Ubuntu)
sudo apt install build-essential clang flex bison g++ gawk gettext git \
  libncurses-dev libssl-dev python3 rsync unzip zlib1g-dev file wget swig time \
  device-tree-compiler cpio mtools dosfstools u-boot-tools

# 2. OpenWrt main (pins Linux 6.18.71)
git clone https://github.com/openwrt/openwrt.git
cd openwrt

# 3. Drop in this target (from branch feature/orange-pi-r2s)
git clone -b feature/orange-pi-r2s https://github.com/cwhite-toba/OpenWrt-RISC.git /tmp/r2s
cp -a /tmp/r2s/target/linux/spacemit target/linux/

# 4. Feeds
./scripts/feeds update -a
./scripts/feeds install -a

# 5. Select Orange Pi R2S + build
cat << 'EOF' > .config
CONFIG_TARGET_spacemit=y
CONFIG_TARGET_spacemit_generic=y
CONFIG_TARGET_spacemit_generic_DEVICE_xunlong_orangepi-r2s=y
EOF
make defconfig
make -j"$(nproc)"
```

Output lands in `bin/targets/spacemit/generic/`:

- `openwrt-spacemit-generic-xunlong_orangepi-r2s-squashfs-emmc.img.gz` (recommended)
- `openwrt-spacemit-generic-xunlong_orangepi-r2s-ext4-emmc.img.gz`

To also build the Orange Pi RV2 SD-card image (`xunlong_orangepi-rv2`), select
`CONFIG_TARGET_spacemit_generic_DEVICE_xunlong_orangepi-rv2=y` (or enable
`CONFIG_TARGET_MULTI_PROFILE=y` with both devices selected).

### Adding the LuCI web UI (optional)

```sh
./scripts/feeds install luci
echo 'CONFIG_PACKAGE_luci=y'                     >> .config
echo 'CONFIG_PACKAGE_luci-theme-material=y'      >> .config   # optional themes
echo 'CONFIG_PACKAGE_luci-theme-openwrt-2020=y'  >> .config
make defconfig && make -j"$(nproc)"
```

For an optional full-router package set (VPN, adblock/DNS, IPv6, SQM, SMB, diagnostics), see
**[docs/router-build.md](docs/router-build.md)** (note that `config/rv2-router.config` includes
RV2 AP6256 Wi-Fi / `relayd` packages that should be omitted on the wired-only R2S).

---

## Flashing notes (Orange Pi R2S eMMC — read before flashing!)

> ⚠️ **Critical difference from Orange Pi RV2:** The R2S has **no SPI-NOR flash**. Its bootloader
> lives on onboard eMMC:
> - `mmcblk2boot0`: `bootinfo_emmc.bin` (sector 0) + `FSBL.bin` (sector 1)
> - `mmcblk2` unpartitioned gap (sectors 1–32767): `fw_dynamic.itb` (sector 1280) + `u-boot.itb` (sector 2048)

The R2S `*-emmc.img.gz` places Partition 1 (FAT32 boot with `/extlinux/extlinux.conf`, `/boot.scr`,
`/Image`, `/dtb/spacemit/k1-orangepi-r2s.dtb`) starting at **16 MiB (sector 32768)** and Partition 2
(rootfs, `PARTUUID=5452574f-02`) immediately after — matching the live board's eMMC layout so
partitions never collide with U-Boot.

**Bootloader preservation:** The generated image contains zeros in sectors 1–32767 (it does not
redistribute vendor bootloader binaries). When writing to `mmcblk2`, **do not overwrite sectors
1280–8191 with zeros** — either:
1. Back up and restore sectors 1–32767 (`fw_dynamic.itb` + `u-boot.itb`) alongside writing the
   MBR (sector 0) and partitions starting at sector 32768, **or**
2. Write the partitions individually after updating the MBR partition table.

**Recovery:** Hold the board's `BOOT` button while powering on with the white USB 2.0 port
connected to a host PC to enter SpacemiT USB DFU / Fastboot mode.

> **RV2-only uci-defaults:** `base-files/etc/uci-defaults/99-rv2-*` (author-specific static LAN
> `192.168.1.250`, AP6256 STA Wi-Fi template, and `relayd` wireless bridge) are guarded by
> `[ "$(board_name)" = "xunlong,orangepi-rv2" ]` and do **not** run on the Orange Pi R2S.

---

## The target & patches

```
target/linux/spacemit/
├── Makefile                     # BOARD=spacemit, ARCH=riscv64, KERNEL_PATCHVER=6.18, FEATURES+=pcie
├── config-6.18                  # K1 SoC stack + EEPROM/ONIE + PCIe + K1 PHYs + DWC3/XHCI built-in
├── generic/target.mk            # 'generic' subtarget
├── image/                       # R2S 16 MiB eMMC recipe (extlinux.conf + boot.scr) & RV2 SD recipe
├── base-files/                  # 02_network (R2S 4-port provisional LAN; RV2 eth0/eth1),
│                                #   inittab, RV2-guarded uci-defaults, RV2 brcm/ firmware
└── patches-6.18/
    ├── 0001-…-backport-k1-board-enablement…           # K1 SoC/pinctrl/board DTS backport (6.18.71)
    ├── 0002-mmc-sdhci-of-k1-enable-pad-clock…         # SD pad-clock fix (upstream f87b273e4b6d)
    ├── 0003-…-orangepi-rv2-sd-high-speed-only         # RV2 microSD 3.3 V high-speed constraint
    ├── 0004-…-orangepi-rv2-enable-ap6256-sdio-wifi    # RV2 AP6256 SDIO Wi-Fi DTS node
    ├── 0005-…-fix-unaligned-HOST_CONTROL2-access      # sdhci-of-k1 16-bit HOST_CONTROL2 fix
    ├── 0006-rtc-spacemit-p1-enable-…-32KOUT           # PMIC RTC crystal + 32KOUT enable
    ├── 0007-riscv-dts-spacemit-add-orangepi-r2s-board # Full upstream Orange Pi R2S DTS
    ├── 0008-phy-spacemit-add-k1-pcie-combo-and-usb2-phy-drivers # K1 PCIe/combo & USB2 PHY backports
    └── 0009-pci-spacemit-add-k1-pcie-host-controller-driver     # K1 DesignWare PCIe host backport
```

### R2S-focused patches (`0007`–`0009`)

- **0007 — Orange Pi R2S full board DTS.** Updates Linux `6.18.71`'s minimal `k1-orangepi-r2s.dts`
  to the full upstream board description (by Michael Opdenacker): I²C2 AT24 EEPROM + ONIE TLV MAC
  addresses, I²C8 P1 PMIC + regulators, CPU supply references, `motorcomm,auto-sleep-disabled`,
  `pcie1`/`pcie2` + PHYs, `combo_phy`, and `usb_dwc3` + `vcc5v0_usb` (GPIO 126). Omits
  `k1-opp.dtsi` (not in the 6.18 backport).
- **0008 — SpacemiT K1 PCIe/combo and USB2 PHY drivers.** Backports upstream
  `drivers/phy/spacemit/phy-k1-pcie.c` (Alex Elder, `75fb1a33f9ac` — handles both
  `spacemit,k1-combo-phy` and `spacemit,k1-pcie-phy`) and `drivers/phy/spacemit/phy-k1-usb2.c`
  (Ze Huang `fe4bc1a08638`, plus `f0cf0a882a02` and Felix Gu's `clk_disable` fix `a4058c09dd6e`).
- **0009 — SpacemiT K1 PCIe host controller driver.** Backports upstream
  `drivers/pci/controller/dwc/pcie-spacemit-k1.c` (Alex Elder, including PCI IDs `888b1934642b`,
  Encrow Thorne's PERST# RC fix `da2d91bea944`, and Frédéric Mahé's post-link-up speed-change fix
  `d44ddd3ff8ce`) so both PCIe Gen2 x1 root complexes and the dual RTL8125B 2.5GbE NICs enumerate on
  Linux `6.18.71`.

For the inherited RV2-specific patches (`0001`–`0006`), see
[docs/openwrt-sd-mmc-fix.md](docs/openwrt-sd-mmc-fix.md) and
[docs/wifi-ap6256.md](docs/wifi-ap6256.md).

---

## Credits & license

- **Orange Pi R2S fork & port:** Chris White (`cwhite-toba`).
- **Upstream OpenWrt SpacemiT K1 target & RV2 port:** Daniel Shue (`dgshue`).
- **Mainline Linux K1 enablement:** Michael Opdenacker (R2S DTS), Alex Elder (K1 PCIe host &
  PCIe/combo PHY), Ze Huang (K1 USB2 PHY), Yangyu Chen & Hendrik Hamerlinck (K1/RV2 DTS), Iker
  Pedrosa & Yixun Lan (`sdhci-of-k1` / SpacemiT K1).

Target files and patches are licensed **GPL-2.0-only** (see [LICENSE](LICENSE)), matching OpenWrt
and the Linux kernel they derive from. Backported patches retain their upstream authorship, source
links, and license.
