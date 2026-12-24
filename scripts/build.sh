#!/usr/bin/env bash
# ArkOS prototype image builder.
# Run as root:  sudo bash scripts/build.sh
#
# Produces build/arkos.img — a raw disk image:
#   p1: FAT32 "ARKBOOT"   256 MB  GRUB (BIOS + UEFI) + kernel + initramfs
#   p2: ext4 "ARKPERSIST" ~2 GB   rootfs.squashfs + overlayfs upper/work
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$REPO/build"
LOGS="$REPO/logs"
ROOTFS="$BUILD/rootfs"
IMG="$BUILD/arkos.img"
MNT_BOOT="$BUILD/mnt/boot"
MNT_PERSIST="$BUILD/mnt/persist"
ALPINE_BASE="https://dl-cdn.alpinelinux.org/alpine/latest-stable"

mkdir -p "$BUILD" "$LOGS" "$MNT_BOOT" "$MNT_PERSIST"
log() { echo "[build] $*"; }

# --- 1. Alpine minirootfs ---------------------------------------------------
if [ ! -f "$BUILD/minirootfs.tar.gz" ]; then
	log "resolving latest Alpine minirootfs"
	curl -fsSL "$ALPINE_BASE/releases/x86_64/" \
		| grep -oE 'alpine-minirootfs-[0-9.]+-x86_64\.tar\.gz' \
		| sort -Vu | tail -1 > "$BUILD/minirootfs.name"
	NAME=$(cat "$BUILD/minirootfs.name")
	log "downloading $NAME"
	curl -fsSL "$ALPINE_BASE/releases/x86_64/$NAME" -o "$BUILD/minirootfs.tar.gz"
fi

rm -rf "$ROOTFS"
mkdir -p "$ROOTFS"
tar xpf "$BUILD/minirootfs.tar.gz" -C "$ROOTFS"
cp -f /etc/resolv.conf "$ROOTFS/etc/resolv.conf"

log "installing alpine-base + kernel into rootfs"
if ! chroot "$ROOTFS" /sbin/apk add --no-cache alpine-base linux-lts >"$LOGS/apk.log" 2>&1; then
	log "linux-lts unavailable, trying linux-lts-virt"
	chroot "$ROOTFS" /sbin/apk add --no-cache alpine-base linux-lts-virt >>"$LOGS/apk.log" 2>&1
fi

VMLINUX=$(find "$ROOTFS/boot" -maxdepth 1 -name 'vmlinuz*' | head -1)
[ -n "$VMLINUX" ] || { echo "ERROR: no kernel found in rootfs/boot"; ls -la "$ROOTFS/boot"; exit 1; }
log "kernel: $(basename "$VMLINUX")"

# Save the kernel config for reference (wide-driver baseline).
KCFG=$(find "$ROOTFS/boot" -maxdepth 1 -name 'config-*' | head -1 || true)
if [ -n "$KCFG" ]; then
	cp "$KCFG" "$REPO/configs/kernel-lts.config"
	log "kernel config saved to configs/kernel-lts.config"
fi

# --- 2. initramfs -----------------------------------------------------------
log "building initramfs (busybox + all kernel modules)"
IRD="$BUILD/initramfs"
rm -rf "$IRD"
mkdir -p "$IRD/bin" "$IRD/sbin" "$IRD/lib" "$IRD/proc" "$IRD/sys" "$IRD/dev"
cp "$ROOTFS/bin/busybox" "$IRD/bin/busybox"
cp "$ROOTFS"/lib/ld-musl-*.so* "$IRD/lib/" 2>/dev/null || true
for a in $(chroot "$ROOTFS" /bin/busybox --list); do
	ln -sf busybox "$IRD/bin/$a"
	ln -sf ../../bin/busybox "$IRD/sbin/$a"
done
cp "$REPO/configs/initramfs-init" "$IRD/init"
chmod +x "$IRD/init"
# Generate module dependency indexes so initramfs modprobe works.
KVER=$(ls "$ROOTFS/lib/modules" | head -1)
depmod -b "$ROOTFS" -a "$KVER" >/dev/null 2>&1 || true
cp -a "$ROOTFS/lib/modules" "$IRD/lib/modules"
( cd "$IRD" && find . | cpio -o -H newc --quiet | gzip -1 > "$BUILD/initramfs.img" )
log "initramfs: $(du -h "$BUILD/initramfs.img" | cut -f1)"

# --- 3. disk image ----------------------------------------------------------
if [ ! -f "$IMG" ]; then
	log "creating $IMG (256MB FAT32 boot + 2GB ext4 persist)"
	truncate -s 2500M "$IMG"
	sfdisk "$IMG" <<EOF
label: dos
start=2048,   size=524288,  type=c, bootable
start=526336, size=4194304, type=83
EOF
fi

LOOP=$(losetup --find --show --partscan "$IMG")
for _ in 1 2 3 4 5; do [ -b "${LOOP}p1" ] && break; sleep 1; done
[ -b "${LOOP}p1" ] || { echo "ERROR: partition nodes not found"; losetup -d "$LOOP"; exit 1; }

mkfs.fat -F 32 -n ARKBOOT "${LOOP}p1"
mkfs.ext4 -L ARKPERSIST -q "${LOOP}p2"

mount "${LOOP}p1" "$MNT_BOOT"
mount "${LOOP}p2" "$MNT_PERSIST"

log "installing GRUB (legacy BIOS + UEFI)"
grub-install --target=i386-pc --boot-directory="$MNT_BOOT" --no-floppy "$LOOP" >"$LOGS/grub-bios.log" 2>&1
grub-install --target=x86_64-efi --boot-directory="$MNT_BOOT" --efi-directory="$MNT_BOOT" --bootloader-id=ArkOS --removable --no-floppy "$LOOP" >"$LOGS/grub-uefi.log" 2>&1

BOOT_UUID=$(blkid -s UUID -o value "${LOOP}p1")
sed "s/@BOOT_UUID@/$BOOT_UUID/" "$REPO/configs/grub.cfg" > "$MNT_BOOT/grub/grub.cfg"
log "grub.cfg written (boot UUID $BOOT_UUID)"

mkdir -p "$MNT_BOOT/boot"
cp "$VMLINUX" "$MNT_BOOT/boot/vmlinuz-lts"
cp "$BUILD/initramfs.img" "$MNT_BOOT/boot/initramfs.img"

log "packing SquashFS rootfs (zstd)"
mksquashfs "$ROOTFS" "$MNT_PERSIST/rootfs.squashfs" -comp zstd -b 1M >"$LOGS/squashfs.log" 2>&1
mkdir -p "$MNT_PERSIST/upper" "$MNT_PERSIST/work"

sync
umount "$MNT_BOOT"
umount "$MNT_PERSIST"
losetup -d "$LOOP"

log "DONE — image: $IMG ($(du -h "$IMG" | cut -f1) on disk)"