#!/usr/bin/env bash
# QEMU boot tests for build/arkos.img. Safe: no physical drives touched.
# Usage: bash scripts/test-qemu.sh [path-to-image]
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMG="${1:-$REPO/build/arkos.img}"
LOGS="$REPO/logs"
mkdir -p "$LOGS"
MEM=2G
OVMF_CODE=/usr/share/ovmf/x64/OVMF_CODE.4m.fd
OVMF_VARS=/usr/share/ovmf/x64/OVMF_VARS.4m.fd

echo "== Test 1: legacy BIOS boot =="
timeout 180 qemu-system-x86_64 \
	-drive "file=$IMG,format=raw,if=ide" -boot d \
	-m "$MEM" -nographic -no-reboot >"$LOGS/qemu-bios.log" 2>&1 || true
if grep -q "ARKOS: real root" "$LOGS/qemu-bios.log" && ! grep -q "Usage: switch_root" "$LOGS/qemu-bios.log" && ! grep -q "Attempted to kill init" "$LOGS/qemu-bios.log"; then
	echo "BIOS: PASS"
else
	echo "BIOS: FAIL (see $LOGS/qemu-bios.log)"
	tail -25 "$LOGS/qemu-bios.log"
fi

echo "== Test 2: UEFI boot =="
cp -f "$OVMF_VARS" "$REPO/build/OVMF_VARS-test.fd"
timeout 180 qemu-system-x86_64 \
	-drive "file=$OVMF_CODE,format=raw,if=pflash,readonly=on" \
	-drive "file=$REPO/build/OVMF_VARS-test.fd,format=raw,if=pflash" \
	-drive "file=$IMG,format=raw,if=ide" -boot d \
	-m "$MEM" -display none -serial mon:stdio -no-reboot >"$LOGS/qemu-uefi.log" 2>&1 || true
if grep -q "ARKOS: real root" "$LOGS/qemu-uefi.log" && ! grep -q "Usage: switch_root" "$LOGS/qemu-uefi.log" && ! grep -q "Attempted to kill init" "$LOGS/qemu-uefi.log"; then
	echo "UEFI: PASS"
else
	echo "UEFI: FAIL (see $LOGS/qemu-uefi.log)"
	tail -25 "$LOGS/qemu-uefi.log"
fi

echo "== Test 3: rescue mode (direct kernel boot, text-only) =="
VMLINUX=$(find "$REPO/build/rootfs/boot" -maxdepth 1 -name 'vmlinuz*' | head -1)
( sleep 20; printf 'echo RESCUE_OK\nuname -a\nmount | head -5\n'; sleep 8 ) \
	| timeout 90 qemu-system-x86_64 \
		-kernel "$VMLINUX" -initrd "$REPO/build/initramfs.img" \
		-append "console=ttyS0 arkos.mode=rescue" \
		-drive "file=$IMG,format=raw,if=ide" \
		-m 1G -nographic -no-reboot >"$LOGS/qemu-rescue.log" 2>&1 || true
if grep -q "RESCUE_OK" "$LOGS/qemu-rescue.log"; then
	echo "RESCUE: PASS"
else
	echo "RESCUE: FAIL (see $LOGS/qemu-rescue.log)"
	tail -25 "$LOGS/qemu-rescue.log"
fi