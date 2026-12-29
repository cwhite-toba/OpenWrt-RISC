# Orange Pi R2S OpenWrt port plan

## Scope

Add Orange Pi R2S support alongside the existing Orange Pi RV2 support. Keep the
existing RV2 profile and its validated behavior intact. The R2S board is a
SpacemiT K1 / Ky X1 platform, but shared SoC identity is not sufficient reason
to reuse the RV2 board description or its Wi-Fi configuration.

Development branch: `feature/orange-pi-r2s`

## Confirmed R2S hardware observations

The current Armbian-derived installation reported by the board owner has:

- SpacemiT K1 / Ky X1, eight online harts, 2 GiB RAM.
- Approximately 8 GB eMMC.
- Two native K1 EMAC interfaces (`eth0`, `eth1`).
- Two PCIe root complexes, each enumerating at Gen 2 x1.
- Two Realtek RTL8125B 2.5GbE PCIe NICs (`eth2`, `eth3`), currently bound
  to `r8169`.
- The native EMACs attach to PHY UID `0x4f51e91b`.
- At the captured diagnostic point, `eth1` and `eth3` had carrier and DHCP
  leases; `eth0` and `eth2` did not. This is a point-in-time observation,
  not proof of a defective port.

The R2S does not have confirmed AP6256 Wi-Fi hardware. Do not select the RV2
AP6256 firmware, NVRAM, SDIO node, or wireless bridge defaults for the R2S
without positive hardware evidence.

## Existing OpenWrt target findings

The existing `target/linux/spacemit` target is built around the RV2:

- The image profile currently defines only `xunlong_orangepi-rv2`.
- Its boot image is a two-partition MBR image: FAT boot partition containing
  `boot.scr`, `Image`, and a DTB; Linux rootfs partition.
- The boot script resolves rootfs by PARTUUID of partition 2 and loads the
  kernel and DTB from partition 1.
- The SD image script explicitly assumes the board's boot firmware (U-Boot /
  OpenSBI) is already installed in SPI-NOR.
- Kernel patch 0001 backports K1 SoC support and board DTS files, including the
  RV2, but does not add `k1-orangepi-r2s.dts`.
- Patch 0003 constrains the RV2 microSD interface to 3.3 V high-speed mode.
  That workaround must remain RV2-specific unless the R2S SD interface is
  independently shown to need it.
- The shared kernel config already enables the K1 EMAC, SDHCI, PCIe-related
  platform infrastructure only where selected by the final config, and
  Realtek PHY support; the exact PCI host and RTL8125 driver selections still
  need a config audit before the R2S image is built.

## Upstream R2S device-tree reference

Linux mainline has an R2S-specific board DTS named
`k1-orangepi-r2s.dts`. The current mainline version describes:

- UART0 serial console.
- Both native K1 EMACs and their Motorcomm PHY reset GPIOs.
- Eight-bit HS400 eMMC.
- I2C EEPROM / ONIE TLV MAC address data and the P1 PMIC.
- Both PCIe controllers and their PHY/pinctrl setup.
- USB3 host power control.

This is a much better starting point than cloning the RV2 DTS. However, the
current mainline DTS has evolved beyond the 6.18 kernel base used by this
OpenWrt target. Its dependencies and binding/driver availability must be
checked before copying it verbatim. In particular, audit the NVMEM ONIE layout,
clock/pinctrl groups, PMIC regulators, PCIe PHY support, and USB3 power
sequencing against the exact 6.18 source used by the OpenWrt build.

Reference:
- https://code.googlesource.com/linux/torvalds/linux/+/refs/heads/master/arch/riscv/boot/dts/spacemit/k1-orangepi-r2s.dts
- https://lkml.iu.edu/2511.1/01462.html
- https://lists.infradead.org/pipermail/linux-riscv/2025-November/080646.html

## Initial implementation staged on the working fork

Commit `0490f0355e45740e8d9ad896412b95521bda47ae` adds
`patches-6.18/0007-riscv-dts-spacemit-add-orangepi-r2s-board.patch`.
It adds the upstream R2S board DTS and registers its DTB in the kernel
SpacemiT DTS Makefile. The upstream `k1-opp.dtsi` include is omitted because
that file is not part of the current 6.18 backport.

This is a source-only, unvalidated first increment. It deliberately does not
add an OpenWrt image profile or change the RV2 boot script. The R2S boot
medium, rootfs placement, and recovery method must be resolved before adding
an image profile that could be mistaken for bootable.

The upstream Linux DTS uses the compatible string
`xunlong,orangepi-r2s`, while the captured vendor live tree reports
`spacemit,orangepi-r2s`. Keep the upstream board compatible for the
upstream-derived DTS and validate the live/vendor distinction before final
device matching is decided.

## Implementation sequence

1. **DTS compatibility audit**
   - Compare the R2S mainline DTS with the exact 6.18 DTS files and bindings
     after applying the existing OpenWrt patch series.
   - Identify features that are safe to backport independently.
   - Keep R2S-only changes isolated; do not alter RV2 behavior.

2. **Board profile**
   - Add `xunlong_orangepi-r2s` as a separate image device profile.
   - Use the R2S-compatible DTB name and board compatible string.
   - Do not include RV2 Wi-Fi packages or firmware in the R2S-specific profile.

3. **Storage and boot**
   - Establish whether the first supported image should boot from microSD,
     install to eMMC, or directly image eMMC.
   - Preserve the existing SPI-NOR bootloader assumption unless the R2S boot
     chain is proven different.
   - Verify that U-Boot's selected `devtype/devnum` matches the media being
     booted before relying on the current PARTUUID-based boot script.
   - Never test an image-writing procedure against the only working eMMC
     installation; use a recoverable SD boot path first.

4. **Networking**
   - Enable and validate both native EMACs independently.
   - Enable both PCIe root complexes and the RTL8125B NICs; initially retain
     the in-tree `r8169` driver unless controlled tests show a specific
     deficiency.
   - Verify PHY reset timing, link transitions, MAC address sourcing, PCIe
     enumeration, throughput, and error counters.

5. **Build and hardware validation**
   - Reproduce the existing RV2 build before declaring the shared target sound.
   - Build the R2S image and inspect its partition table, DTB, kernel config,
     and package manifest before flashing.
   - Validate serial boot, rootfs discovery, eMMC, both native Ethernet ports,
     both PCIe NICs, USB3, reboot, and cold boot on real hardware.
   - Record observed results separately from assumptions in STATUS.md.

## Current blockers / evidence still needed

- Capture the board's live device tree (`dtc -I fs -O dts /proc/device-tree`)
  and bootloader environment / boot source.
- Complete the requested kernel config, module, networkd, and boot-file
  diagnostics from the R2S installation.
- Confirm whether the current R2S board has any onboard Wi-Fi device.
- Confirm a safe recovery route before writing to eMMC.

No hardware-writing, bootloader, or production-device changes are authorized by
this plan. The first implementation changes should be source-only and
independently buildable.
