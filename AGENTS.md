# ArkOS — Agent Rules

- At the start of every chat, read `PROJECT.md` and `STATUS.md` before planning or editing.
- Priorities: (1) wide x86_64 hardware support (UEFI + legacy BIOS + text rescue), (2) light, polished Wayland DE (C or Rust), (3) small read-only image (SquashFS + overlayfs).
- Never run destructive disk commands (`dd`, `mkfs`, `fdisk`, `parted`) on physical drives (`/dev/sd*`, `/dev/nvme*`). Test images in QEMU only.
- Redirect verbose build logs to `logs/` and inspect only the last ~80 lines or filtered errors.
- Before ending a milestone, update `STATUS.md` with: what changed, exact commands verified, known issues, and the next single task.
