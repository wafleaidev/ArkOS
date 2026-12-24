# ArkOS — Status

## Milestone 1: bootable prototype image — DONE (2026-12-24)

### What changed
- **Base decision:** Alpine minirootfs + apk packages + custom scripts (not Buildroot/mkosi). Recorded in PROJECT.md §8.
- `scripts/build.sh` — builds `build/arkos.img`:
  - p1: FAT32 `ARKBOOT` 256 MB — GRUB legacy BIOS (i386-pc) + UEFI (x86_64-efi, `--removable`), kernel, initramfs, shared `grub.cfg`.
  - p2: ext4 `ARKPERSIST` 2 GB — `rootfs.squashfs` (zstd) + overlayfs `upper/`/`work/`.
- `configs/initramfs-init` — custom busybox initramfs init:
  - fast-path modprobe of common storage/USB/NVMe drivers; full-module insmod sweep as fallback;
  - finds ARKPERSIST by label or brute-force scan; SquashFS root; overlayfs persistence
    (RAM-overlay fallback); `arkos.mode=rescue` → text-only rescue shell.
- `configs/grub.cfg` — two entries: "ArkOS" and "ArkOS — Rescue (text only)".
- `scripts/test-qemu.sh` — QEMU boot tests (BIOS, UEFI via OVMF, rescue via direct kernel boot).
- Kernel: Alpine `linux-lts` (7.3.11-0-lts); its config saved to `configs/kernel-lts.config` as the wide-driver baseline.

### Verified (exact commands)
- `sudo bash scripts/build.sh` → exit 0; image `build/arkos.img` ≈ 1.4 GB on disk (rootfs 1.2 GB unpacked).
- `bash scripts/test-qemu.sh` → **BIOS: PASS, UEFI: PASS, RESCUE: PASS**
  - BIOS/UEFI pass criteria: `ARKOS: real root mounted` marker present, no `Usage: switch_root`, no `Attempted to kill init`.
  - BIOS log shows full chain: GRUB → kernel 7.3.11-0-lts → initramfs → overlayfs → OpenRC 0.64.3 starting.
  - Rescue log shows `RESCUE_OK` from the busybox shell.

### Bugs found & fixed during build
- Kernel/initrd were copied to the wrong dir (`/` instead of `/boot/` on the FAT partition).
- `ata_piix` missing from the initramfs fast-path driver list (QEMU IDE boot).
- `overlay` module missing from the driver list.
- Brute-force root scan left `/persist` mounted read-only → overlay upperdir failed (now remounted rw).
- RAM-overlay fallback put upperdir/workdir on different mounts → overlayfs rejected (both now under one tmpfs).
- busybox `switch_root` requires PID 1 → must be `exec`'d from the init script (was silently failing).

### Known issues
- Initramfs ships ALL kernel modules (~121 MB compressed) — works everywhere but slow to unpack; trim later.
- Full-module fallback sweep takes ~2–3 min; only triggers when fast path fails.
- No real-hardware testing yet (QEMU only); aarch64, DE, offline content, LLM not started.
- Persistence overlay lives on the same partition as the squashfs (single-partition design); a dedicated persistence partition is a possible later change.

### Next single task
Start the custom DE (priority 2): minimal Wayland shell scaffold (C or Rust) — launcher + terminal + one app window, built into the rootfs via a `de/` directory and an Alpine package or direct binary drop.