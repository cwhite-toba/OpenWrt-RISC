# Orange Pi R2S OpenWrt port plan

## Scope

Add Orange Pi R2S support alongside the existing Orange Pi RV2 support. Keep the
existing RV2 profile and its validated behavior intact. The R2S board is a
SpacemiT K1 / Ky X1 platform, but shared SoC identity is not sufficient reason
to reuse the RV2 board description, boot layout, or Wi-Fi configuration.

Development branch: `feature/orange-pi-r2s`

## Confirmed R2S hardware observations

Captured directly from the board running Armbian (`6.18.71-current-spacemit`,
based on `jmontleon/kernel-ark` branch `fedora-6.18.y-riscv-k1.0`):

- SpacemiT K1 / Ky X1, eight online harts, 2 GiB RAM.
- Onboard 7.28 GiB eMMC (`mmcblk2` at `d4281000.sdh`), with 4 MiB hardware boot
  partitions (`mmcblk2boot0`, `mmcblk2boot1`).
- **No SPI-NOR flash:** `/proc/mtd` is empty and no `/dev/mtd*` device exists.
- **No edge microSD slot:** board exposes only a 10-pin TF transfer mezzanine
  connector; both live vendor DT and mainline DT keep `sdhci0` (`d4280000`) and
  `sdhci1` (`d4280800`) disabled.
- Two native K1 EMAC interfaces (`eth0`, `eth1`) attached to Motorcomm YT8531
  PHYs (UID `0x4f51e91b`).
- Two PCIe root complexes (`pcie1`, `pcie2`), each enumerating at Gen 2 x1.
- Two Realtek RTL8125B 2.5GbE PCIe NICs (`eth2`, `eth3`), bound to `r8169`.
- No confirmed onboard Wi-Fi hardware. Do not carry over RV2 AP6256 firmware,
  NVRAM, SDIO node, or wireless-bridge defaults for the R2S.

## Implemented changes & full image build validation (OpenWrt `main` / Linux `6.18.71`)

Validated end-to-end in an OpenWrt `main` buildroot (`LINUX_VERSION-6.18 = .71`,
RISC-V `gcc-15.3.0` + `musl` toolchain, multi-profile build for both RV2 and R2S):

- **Kernel patches (`target/linux/spacemit/patches-6.18/`):**
  - `0001-riscv-dts-spacemit-backport-k1-board-enablement-from.patch`: refreshed
    hunk context/offsets for stock `6.18.71` (`stdout-path = "serial0:115200n8"`
    in RV2/BPI-F3/Jupiter and `gmac0_clk_ref_cfg`/`gmac1_clk_ref_cfg` in
    `k1-pinctrl.dtsi`). Resulting RV2 DTS content is preserved with zero
    regression (EMAC, `sdhci0` `no-1-8-v`, `sdhci1` AP6256 Wi-Fi, QSPI SPI-NOR).
  - `0007-riscv-dts-spacemit-add-orangepi-r2s-board.patch`: updated from a
    new-file + Makefile patch to an in-place diff against stock `6.18.71`'s
    existing 90-line `k1-orangepi-r2s.dts` (adding I2C2 EEPROM/ONIE TLV MACs,
    I2C8 P1 PMIC + regulators, CPU supply refs, `motorcomm,auto-sleep-disabled`,
    PCIe1/2 + PHYs, combo PHY, and USB3 host power; `k1-opp.dtsi` omitted).
  - `0008-phy-spacemit-add-k1-pcie-combo-and-usb2-phy-drivers.patch`: backports
    upstream `torvalds/linux` `drivers/phy/spacemit/phy-k1-pcie.c` (Alex Elder,
    `75fb1a33f9ac`, supporting both `spacemit,k1-combo-phy` and
    `spacemit,k1-pcie-phy`) and `drivers/phy/spacemit/phy-k1-usb2.c` (Ze Huang
    `fe4bc1a08638`, plus `f0cf0a882a02` and Felix Gu's `clk_disable` fix
    `a4058c09dd6e`), adapted for 6.18 (`devm_kzalloc`).
  - `0009-pci-spacemit-add-k1-pcie-host-controller-driver.patch`: backports
    upstream `torvalds/linux` `drivers/pci/controller/dwc/pcie-spacemit-k1.c`
    (Alex Elder, including PCI IDs `888b1934642b`, PERST# RC fix `da2d91bea944`,
    and post-link-up speed-change fix `d44ddd3ff8ce`), adapted for 6.18
    (`devm_kzalloc`, `dw_pcie_find_capability`, `PCIE_LINK_WIDTH_SPEED_CONTROL`,
    `PORT_LOGIC_SPEED_CHANGE`, `PCI_PWRCTRL_SLOT`).
- **Target config & packages:**
  - `target/linux/spacemit/Makefile`: added `pcie` to `FEATURES`.
  - `target/linux/spacemit/config-6.18`: enabled `EEPROM_AT24=y`,
    `NVMEM_LAYOUT_ONIE_TLV=y`, `PCI=y`, `PCI_MSI=y`, `PCIEPORTBUS=y`,
    `PCIE_DW{,_HOST}=y`, `PCIE_SPACEMIT_K1=y`, `PCI_PWRCTRL{,_SLOT}=y`,
    `PHY_SPACEMIT_K1_PCIE=y`, `PHY_SPACEMIT_K1_USB2=y`,
    `USB_DWC3{,_HOST,_GENERIC_PLAT}=y`, `USB_XHCI_PLATFORM=y`, and GCC 15
    RISC-V defaults (`RISCV_ISA_ZABHA=y`, `RISCV_PROBE_VECTOR_UNALIGNED_ACCESS=y`).
- **Board isolation & R2S eMMC image recipe:**
  - Guarded `99-rv2-lan`, `99-rv2-wifi-sta`, and `99-rv2-zz-bridge` with
    `[ "$(board_name)" = "xunlong,orangepi-rv2" ] || exit 0`.
  - Added provisional all-LAN `02_network` mapping (`eth0 eth1 eth2 eth3`) for
    `xunlong,orangepi-r2s` until chassis port ordering is confirmed on hardware.
  - Added `Device/xunlong_orangepi-r2s` (`DEVICE_PACKAGES := kmod-r8169`,
    pulling `r8169-firmware` with `rtl8125b-2.fw`), `gen_spacemit_emmc_img.sh`
    (p1 @ sector 32768 / 16 MiB, disk ID `0x5452574f`), `extlinux-r2s.conf`, and
    `boot-r2s.scr.txt`. Updated `image/Makefile` to `libdeflate-gzip`.
- **Verified build artifacts (`make -j14`, exit 0):**
  - Compiled kernel objects verified: `phy-k1-pcie.o`, `phy-k1-usb2.o`,
    `pcie-spacemit-k1.o`, `at24.o`, `onie-tlv.o`, `dwc3-generic-plat.o`,
    `r8169.ko`, `rtl8125b-2.fw`.
  - `arch/riscv/boot/Image` (19 MiB), `k1-orangepi-r2s.dtb` (32 KiB, zero DTC
    warnings), `k1-orangepi-rv2.dtb` (33 KiB, zero DTC warnings).
  - `openwrt-spacemit-generic-xunlong_orangepi-r2s-squashfs-emmc.img.gz` (9.8 MiB)
    and `*-ext4-emmc.img.gz` (11 MiB) — verified via `fdisk -l` (p1 @ sector
    32768 = 16 MiB, p2 @ sector 165888, disk ID `0x5452574f`) and `mdir`/`mtype`.
  - `openwrt-spacemit-generic-xunlong_orangepi-rv2-squashfs-sdcard.img.gz` (9.8 MiB)
    and `*-ext4-sdcard.img.gz` (11 MiB) — verified p1 @ sector 2048 (no regression).

## Linux `6.18.71` kernel configuration & driver audit

Audited directly against OpenWrt's patched `linux-6.18.71` source tree,
`target/linux/generic/config-6.18`, and `target/linux/spacemit/config-6.18`:

| Subsystem | DTS compatible / HW | In stock `6.18.71`? | Current `config-6.18` | Action needed for R2S |
|---|---|---|---|---|
| SoC core (CCU, reset, pinctrl, GPIO, PDMA, UART0) | `spacemit,k1-*` | Yes | Enabled (`=y`) | Ready |
| Native 1GbE EMAC (`eth0`, `eth1`) | `spacemit,k1-emac` | Yes (`k1_emac.c`) | `SPACEMIT_K1_EMAC=y` | Ready (depends on NVMEM below) |
| Motorcomm YT8531 PHY (`0x4f51e91b`) | `motorcomm` | Yes (`motorcomm.c`) | `MOTORCOMM_PHY=y` | Ready |
| eMMC storage (`d4281000`) | `spacemit,k1-sdhci` | Yes (`sdhci-of-k1.c`) | `MMC_SDHCI_OF_K1=y` | Ready |
| P1 PMIC, regulators, RTC | `spacemit,p1` | Yes (`simple-mfd-i2c.c`, `spacemit-p1.c`, `rtc-spacemit-p1.c`) | Enabled (`=y`) | Ready |
| I2C2 EEPROM + ONIE TLV MACs | `atmel,24c02`, `onie,tlv-layout` | Yes (`at24.c`, `onie-tlv.c`) | **Not set** | **Required before boot:** enable `CONFIG_EEPROM_AT24=y` and `CONFIG_NVMEM_LAYOUT_ONIE_TLV=y`; otherwise `k1_emac` hits `-EPROBE_DEFER` on `of_get_mac_address()` for `nvmem-cells` |
| PCIe host controllers (`pcie1`, `pcie2`) | `spacemit,k1-pcie` | **No** (absent in 6.18.71) | `CONFIG_PCI` / `PCIE_DW_HOST` unset; `FEATURES` lacks `pcie` | **Requires driver backport** (`pcie-spacemit-k1`) + `FEATURES += pcie` + PCI/MSI/DW host config |
| PCIe / Combo / USB2 PHYs | `spacemit,k1-pcie-phy`, `k1-combo-phy`, `k1-usb2-phy` | **No** (`drivers/phy/spacemit/` absent in 6.18.71) | `GENERIC_PHY=y` only | **Requires driver backport** before PCIe NICs or USB3 can enumerate |
| RTL8125B 2.5GbE (`eth2`, `eth3`) | PCIe `r8169` (`rtl8125b-2.fw`) | Yes (`r8169_main.c`) | `REALTEK_PHY=y`; `R8169` unset | Select `kmod-r8169` (pulls `r8169-firmware`) once `FEATURES += pcie` and K1 PCIe/PHY drivers are present |
| USB3 host controller | `spacemit,k1-dwc3` | Yes (`dwc3-generic-plat.c`) | `USB_DWC3*` & `USB_XHCI_PLATFORM` unset | Enable `USB_DWC3`, `USB_DWC3_HOST`, `USB_DWC3_GENERIC_PLAT`, `USB_XHCI_PLATFORM` alongside K1 USB2/combo PHY backports |

**Key takeaway:** Stock OpenWrt `6.18.71` already has every driver needed for a
minimal serial + eMMC + dual-1GbE (`eth0`/`eth1`) boot once `EEPROM_AT24` and
`NVMEM_LAYOUT_ONIE_TLV` are enabled. Bringing up the two RTL8125B 2.5GbE ports
(`eth2`/`eth3`) and USB3 on `6.18.71` requires backporting the upstream SpacemiT
K1 PCIe controller and PHY drivers (the reason Armbian's `6.18.71-current-spacemit`
uses `jmontleon/kernel-ark` rather than vanilla `6.18.71`).

## Resolution of DTS `compatible` discrepancy

- **Mainline Linux (`6.18.71` & master):** `compatible = "xunlong,orangepi-r2s", "spacemit,k1";`
- **Live Armbian DTB:** `compatible = "spacemit,orangepi-r2s", "spacemit,k1-x";`
- **Investigation findings:**
  - The `"spacemit,k1-x"` string originates from SpacemiT's downstream/Bianbu
    device trees carried in Armbian's `kernel-ark` branch.
  - Grepping all of Linux `6.18.71` (`drivers/` and `arch/riscv/` outside `dts/`)
    confirms **zero kernel drivers** match `"spacemit,k1-x"` o
    `"spacemit,orangepi-r2s"`.
  - OpenWrt uses the root `compatible` first entry as `board_name` fo
    `board.d/02_network` and `sysupgrade` `SUPPORTED_DEVICES` matching.
  - U-Boot on K1 (verified on RV2 with vendor U-Boot and on R2S with Armbian
    U-Boot via `extlinux.conf`) loads the explicitly named DTB file and boots
    mainline `"xunlong,orangepi-*"` DTBs without issue.
- **Decision:** Retain mainline `"xunlong,orangepi-r2s", "spacemit,k1"`.

## Resolved R2S boot and storage strategy

Confirmed from the live R2S hardware (`/proc/mtd`, `lsblk`, `fdisk -l`,
`/boot/extlinux/extlinux.conf`, `/proc/cmdline`):

1. **Primary storage & rootfs:** Onboard **7.28 GiB eMMC** (`&emmc` at
   `0xd4281000`, `mmcblk2`). Keep `sdhci0` and `sdhci1` disabled unless an
   external TF mezzanine adapter is physically attached and verified.
2. **Actual bootloader layout (no SPI-NOR):**
   - `/dev/mmcblk2boot0` (4 MiB eMMC boot hardware partition): `bootinfo_emmc.bin`
     (sector 0) + `FSBL.bin` (sector 1).
   - `/dev/mmcblk2` user area leading gap (**sectors 0–32767 = 16 MiB**):
     `fw_dynamic.itb` (OpenSBI, sector 1280) and `u-boot.itb` (U-Boot, sector 2048).
   - `/dev/mmcblk2p1` (MBR `dos`, starting at **sector 32768 = 16 MiB**): rootfs
     containing `/boot/extlinux/extlinux.conf` (`kernel /boot/Image`,
     `fdt /boot/dtb/spacemit/k1-orangepi-r2s.dtb`, `append ...`).
3. **Why RV2's image recipe (`gen_spacemit_sdcard_img.sh`) CANNOT be reused:**
   - RV2 assumes SPI-NOR holds U-Boot and lets `ptgen` start partition 1 at
     **sector 2048 (1 MiB)** — which directly collides with `u-boot.itb` at
     sector 2048 on the R2S eMMC.
   - Writing a raw full-disk image from sector 0 with zeros in sectors 1–32767
     would also erase `fw_dynamic.itb` (sector 1280) and `u-boot.itb` (sector 2048)
     from the eMMC user area.
4. **R2S image & flashing design (for next milestone):**
   - Create an **R2S-specific image recipe** (leaving RV2 untouched) with MBR
     partition 1 starting at **sector 32768 (16 MiB)** (matching the live eMMC
     layout with ample headroom past `fw_dynamic.itb` + `u-boot.itb`):
     - Partition 1 (boot, FAT32 or ext4): `extlinux/extlinux.conf` (proven with
       the board's existing U-Boot; optional `boot.scr` fallback), `Image`, and
       `dtb/spacemit/k1-orangepi-r2s.dtb` (no initrd needed).
     - Partition 2 (rootfs, squashfs + f2fs overlay or ext4): resolved via
       `root=PARTUUID=<diskid>-02 rw rootwait`.
   - **Bootloader preservation rule:** Either flash only the MBR partition table
     + partitions ≥ sector 32768 (preserving sectors 1280–8191 on `mmcblk2`), o
     bundle/restore `fw_dynamic.itb` + `u-boot.itb` in the eMMC flashing flow.
   - **Recovery path:** USB DFU / Fastboot over the white USB 2.0 port (hold the
     `BOOT` button at power-on) using the board owner's existing reflashing tools.

## Next steps (hardware validation & upstreaming)

1. Flash `openwrt-spacemit-generic-xunlong_orangepi-r2s-squashfs-emmc.img.gz`
   onto the R2S eMMC **preserving sectors 1280–8191** (`fw_dynamic.itb` +
   `u-boot.itb`) and capture the serial console log (`ttyS0`, `115200 8N1`).
2. Verify on real hardware:
   - U-Boot `extlinux/extlinux.conf` boot handoff and `PARTUUID=5452574f-02`
     squashfs + f2fs overlay mount on eMMC.
   - Factory ONIE EEPROM MAC addresses on `eth0` and `eth1` (no `-EPROBE_DEFER`).
   - PCIe Gen2 x1 link training on both `pcie1` and `pcie2` and `r8169` +
     `rtl8125b-2.fw` bring-up on `eth2` and `eth3`.
   - USB 3.0 host enumeration and cold/warm reboot behavior.
3. Map physical chassis port labels to Linux interfaces (`eth0`–`eth3`) and
   replace the provisional all-LAN `02_network` entry with finalized LAN/WAN
   defaults.
4. Record hardware-test results in `STATUS.md`, then prepare a clean upstream PR.

No hardware-writing, bootloader, or production-device changes have been made.
