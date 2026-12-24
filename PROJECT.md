# PROJECT.md — ArkOS (working name)

> A minimal, survival-oriented Linux distribution that boots on nearly any
> hardware and fits on anything from a 32 GB USB stick to a portable SSD.
> Status: concept phase — nothing built yet.

## 1. Vision

Most "lightweight" distros are still built for desktop use. ArkOS is built for
**resilience**: it should boot when everything else is dead, run fully offline,
and still be useful. Think "digital survival kit that happens to be an OS."

Competitors (RefugiOS, Tails, Alpine-based rescue distros, Guix System rescue
images) are either too heavy for tiny media or not focused on the survival use
case. ArkOS fills that gap.

## 2. Core requirements

| # | Requirement | Notes |
|---|-------------|-------|
| R1 | Minimal Linux kernel | Custom or stock LTS kernel, trimmed config; initramfs with broad hardware drivers |
| R2 | Fits on 32 GB USB | Target total image ≤ 8–16 GB including all bundled content |
| R3 | Boots on nearly every hardware | **Top priority.** x86_64 primary; aarch64 is a nice-to-have post-v1; UEFI + legacy BIOS; broad driver set; fallback modes (text-only rescue mode) |
| R4 | Own minimal DE, built from scratch | Not GNOME/KDE/Xfce. Light but visually polished — custom shell (Wayland), not bare-bones |
| R5 | Offline maps | e.g. OpenStreetMap tiles via a local tile server + offline map viewer (Organic Maps data / MBtiles) |
| R6 | Offline Wikipedia | Kiwix-format ZIM archive of Wikipedia (user-chosen size: full ~100 GB, "everything" ~20 GB, or small pick ~5 GB) |
| R7 | Offline Wikimedia content | User-selectable archives (Kiwix ZIM files: Wiktionary, Wikibooks, iFixit, etc.) — downloaded by the user, not shipped by default |
| R8 | Small local LLM (~3B) | Quantized GGUF model (e.g. Qwen3-4B / Llama-3.2-3B at Q4) via llama.cpp; runs on CPU; graceful degradation on low-RAM machines. RAG over local wiki/maps content is a nice-to-have, not v1 |
| R9 | Small browser | Light browser (e.g. Firefox ESR with reduced UI, or a minimal browser) for when internet IS available; works offline too (reads local content) |
| R10 | Read-only by default | SquashFS root, overlayfs for persistence, survives sudden power loss; optional persistent home/config |

## 3. Proposed architecture (draft)

- **Base:** Buildroot or Alpine-based rootfs → minimal image, easy to audit.
  (Buildroot preferred for full control; Alpine as a faster prototype path.)
- **Boot:** GRUB (UEFI + BIOS) + custom initramfs with wide driver set
  (virtio, NVMe, USB3, common NIC/Wi-Fi). Kernel: LTS, trimmed but broad.
- **Desktop:** Custom minimal DE built in-house.
  - First milestone: Wayland-based single-app kiosk shell OR
    terminal-first UI (fuzzel/waybar-free, just a launcher + key apps).
  - Language: C or Rust + Wayland; avoid Electron-class heaviness.
- **Offline content stack:**
  - Kiwix serving ZIM files over localhost; browser opens local Kiwix UI.
  - Local tile server (e.g. Martin/tileserver-gl) + simple offline map viewer.
- **LLM stack:** llama.cpp server + tiny local chat UI (or CLI).
  Model ~2–3 GB on disk at Q4 quantization; optional, not required for boot.
- **Browser:** Minimal preconfigured browser; offline mode reads Kiwix/map
  endpoints on localhost.
- **Persistence:** overlayfs on USB; read-only base; user content partition.

## 4. Storage budget (32 GB target)

| Component | Size (approx.) |
|-----------|----------------|
| Kernel + base system | 1–2 GB |
| Custom DE + apps | 0.5 GB |
| LLM (3B, Q4 GGUF) | 2–3 GB |
| Browser + deps | 0.5 GB |
| Small Wikipedia ZIM | 5–10 GB |
| Map tiles (regional pack) | 2–5 GB |
| Free / persistence | rest |

Feasible on 32 GB if the "small ZIM" choice is made; full Wikipedia (~100 GB
compressed ZIM) requires a larger drive or network fetch.

## 5. Feasibility assessment

**Overall: FEASIBLE.** All components exist as mature open-source pieces:

- Kernel/distro build: well-trodden (Buildroot/Alpine/mkosi).
- Offline content: Kiwix ZIMs and OSM tile packs are proven, offline-first.
- Small LLM: llama.cpp runs 3B models fine on modest CPU-only hardware.
- Custom DE: the hardest part, but "minimal" is the point — a launcher,
  a terminal, a browser window and a chat window is achievable in Rust/C.

**Risks / unknowns:**
- "Nearly every hardware" — impossible to guarantee; mitigate with broad
  drivers, text-mode rescue fallback, and testing matrix.
- RAM: a 3B LLM wants ≥ 4–8 GB RAM; low-end machines need a no-LLM mode.
- Custom DE scope creep — keep v1 to "one window, a few apps."
- Wayland vs X11 on very old GPUs: provide an X11/fallback path.

## 6. Can I build it myself?

**Yes — in stages, within this environment.**

| Stage | What I can do | Feasibility for me |
|-------|---------------|--------------------|
| 1. Prototype image | Alpine/mkosi-based image with kernel, Kiwix, llama.cpp, browser, bootable on USB | High |
| 2. Offline content tooling | Scripts to fetch/select ZIM + OSM tile packs | High |
| 3. Custom DE v1 | Small Wayland launcher + app shell (Rust or C) | High |
| 4. LLM integration | llama.cpp + minimal chat UI wired into the DE | High |
| 5. Hardware boot testing | Only possible on real hardware I can be given (VM for x86 testing) | Partial — needs user hardware |
| 6. Broad-hardware validation | User-driven testing across machines; I provide the test matrix + ISO | Partial |

Biggest constraint: I cannot test every physical machine. I can build the
image and tooling fully; hardware spread-out verification needs the user's
machines.

## 7. Decisions (confirmed by user)

**Priority order:**
1. **Wide hardware support** — boots on the widest possible range of machines.
2. **Light yet good-looking DE** — minimal, but visually pleasant, not bare.
3. **Small image** — matters, but after the two above.

**Nice-to-have (not required for first release):**
- LLM with RAG over the user's downloaded wiki/map content.
- aarch64 support.

**Still open:** final project name (working name: ArkOS).

## 8. Base decision (prototype, confirmed)

**Chosen: Alpine-based rootfs (apk packages) + custom build scripts.**
- Not Buildroot (slower iteration; revisit if we need per-package control later) and not mkosi (no benefit for this layout).
- Rationale: fastest path to a bootable image here; Alpine's kernel ships a broad driver set (priority #1); apk extraction keeps the image small and auditable.
- Boot: GRUB legacy BIOS + UEFI from one FAT32 partition; SquashFS root + overlayfs persistence on an ext4 partition; text-only rescue mode via `arkos.mode=rescue` kernel cmdline.

## 9. Next steps (when approved), ordered by priority

1. Bootstrap buildroot/mkosi prototype on x86_64 — widest hardware support
   first: broad driver set, UEFI + BIOS boot, text-mode rescue fallback.
2. Add Kiwix + sample ZIM, llama.cpp + a small GGUF, minimal browser.
3. Build DE v1 — light but polished: custom Wayland shell with a proper
   visual identity, not a bare launcher.
4. Assemble bootable ISO/USB image, test in VM.
5. Publish image + hardware test checklist for the user to validate broadly.
6. Post-v1 nice-to-haves: LLM RAG over local content; aarch64 image.