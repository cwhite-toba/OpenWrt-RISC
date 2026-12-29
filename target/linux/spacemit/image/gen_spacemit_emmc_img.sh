#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Copyright (C) 2026 Chris White <cwhite@tobafoods.com>
#
# Build a 2-partition MBR eMMC image for the Orange Pi R2S (SpacemiT K1):
#   p1 = FAT32 boot @ 16 MiB (sector 32768): extlinux/extlinux.conf, boot.scr,
#        Image, dtb/spacemit/k1-orangepi-r2s.dtb, dtb
#   p2 = rootfs (squashfs or ext4), PARTUUID=5452574f-02
#
# The R2S has no SPI-NOR flash; its bootloader lives on onboard eMMC:
#   - mmcblk2boot0: bootinfo_emmc.bin (sector 0) + FSBL.bin (sector 1)
#   - mmcblk2 user area: fw_dynamic.itb (sector 1280) + u-boot.itb (sector 2048)
# Starting p1 at 16 MiB (sector 32768) matches the vendor/Armbian layout and
# leaves sectors 1..32767 unpartitioned for OpenSBI + U-Boot. When writing to
# eMMC, preserve sectors 1280..8191 (or restore fw_dynamic.itb and u-boot.itb).

set -ex
[ $# -eq 5 ] || {
    echo "SYNTAX: $0 <file> <bootfs image> <rootfs image> <bootfs size MB> <rootfs size MB>"
    exit 1
}

OUTPUT="$1"
BOOTFS="$2"
ROOTFS="$3"
BOOTFSSIZE="$4"
ROOTFSSIZE="$5"

head=4
sect=63

# Place p1 starting at 16 MiB (sector 32768) with fixed MBR disk signature
# 0x5452574f ("OWRT") so extlinux.conf resolves root=PARTUUID=5452574f-02.
set $(ptgen -o "$OUTPUT" -h "$head" -s "$sect" -S 0x5452574f -l 1024 \
	-t c -p ${BOOTFSSIZE}M@16M \
	-t 83 -p ${ROOTFSSIZE}M 2>/dev/null)

BOOTOFFSET="$(($1 / 512))"
ROOTFSOFFSET="$(($3 / 512))"

dd bs=512 if="$BOOTFS" of="$OUTPUT" seek="$BOOTOFFSET" conv=notrunc
dd bs=512 if="$ROOTFS" of="$OUTPUT" seek="$ROOTFSOFFSET" conv=notrunc
