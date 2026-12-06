# Performance & Rewrite Optimization TODO

Audit of `dots-hyprland` (Quickshell/QML + shell + Python glue). Ordered by impact vs. effort.

---

## Phase 1 — Quick QML & Shell Wins (No New Toolchain)

- [x] **Lazy-load hidden startup windows in `dots/.config/quickshell/ii/shell.qml` (lines 27–33)**
  - `AppDrawerWindow`, `SpotlightWindow`, `NotesWindow`, `KDEDrawer`, `SettingsWindow` are instantiated eagerly at shell startup.
  - Wrap each in Quickshell `LazyLoader` using `activeAsync` (or `loading: true` without touching `.item` synchronously, per Quickshell v0.3.1 docs).
  - Verify IPC handlers / global shortcuts still open each window cleanly.

- [x] **Remove unnecessary Python math forks in `dots/.config/quickshell/ii/scripts/colors/switchwall.sh` (lines 358–359)**
  - Replace the two `python3 -c "import math; print(math.ceil(...))"` calls with `awk` or bash integer math.

- [x] **Consolidate duplicate `jq` and `hyprctl monitors -j` calls in `dots/.config/quickshell/ii/scripts/colors/switchwall.sh`**
  - Lines 18, 44, 200, 225–254, 311, 349–353 repeatedly invoke `jq` and `hyprctl` on the same config/monitor data.
  - Read `SHELL_CONFIG_FILE` and `hyprctl monitors -j` once per run and cache values in shell variables.

- [x] **Eliminate duplicate image quantization in `dots/.config/quickshell/ii/scripts/colors/switchwall.sh` (lines 480–497)**
  - `generate_colors_material.py` is still needed for custom HCT terminal color harmonization (`--termscheme`, `--blend_bg_fg`, `--harmony`, `--term_fg_boost`), so instead of removing it, reuse the `#RRGGBB` source hex `matugen` just wrote to `color.txt` (`--color` instead of `--path`).
  - Drops `generate_colors_material.py` from 175 ms → 54 ms (3.2x faster) while keeping 100% token parity.

- [x] **Gate GPU subprocess polling in `dots/.config/quickshell/ii/services/ResourceUsage.qml` (lines 108–115)**
  - `gpuInfoProc` spawns `get_dgpuinfo.sh` / `get_amd_dgpu.sh` / `get_amd_igpu.sh` every tick even when no GPU widget is visible.
  - Gate `gpuInfoProc` on active consumer visibility (same pattern as `CavaService.qml`), or read AMD sysfs directly via `FileView`.

- [x] **Cache `Fuzzy.prepare()` lists in `Anime.qml` and `AiChat.qml`**
  - `dots/.config/quickshell/ii/modules/ii/sidebarLeft/Anime.qml:377`
  - `dots/.config/quickshell/ii/modules/ii/sidebarLeft/AiChat.qml:576`
  - Move `Fuzzy.prepare(...)` out of per-keystroke `.map()` into a cached property (matching `Cliphist.qml`, `Emojis.qml`, and `AppSearch.qml`).

---

## Phase 2 — Rust Rewrite Candidates (Re-evaluated)

- [x] **Wallpaper thumbnailer — already native C++ (`material-color-helper.cpp`)**
  - Discovery: `dots/.config/quickshell/ii/scripts/colors/material-color-helper` (compiled C++) already implements `thumbnail-batch` and is `exec`'d by `generate-thumbnails-magick.sh`.
  - `Wallpapers.qml:236` was trying Python `thumbgen-venv.sh` first (wasting 122 ms failing) before falling back to C++.
  - Fixed `Wallpapers.qml` to invoke `generate-thumbnails-magick.sh` (C++) first, with `thumbgen-venv.sh` as fallback. No Rust rewrite needed.

- [ ] **Unified Rust `switchwall` helper (optional)**
  - With Phase 1 already cutting ~145 ms (`awk` math, combined `jq`, `--color` reuse from `matugen`) and `material-color-helper` already handling thumbnailing in C++, remaining overhead in `switchwall.sh` is mostly Hyprland/awww/mpvpaper orchestration. Only worth rewriting if you want to eliminate the remaining bash orchestration.

---

## Verified — Leave Alone (No Action Needed)

- `dots/.config/quickshell/ii/modules/ii/sysmon/get_processes.py` — Already superseded by compiled C++ binary (`get_processes.cpp` -> `get_processes`).
- `dots/.config/quickshell/ii/services/CavaService.qml` — Single shared `cava` (C) process, properly gated on `MprisController.isPlaying && anyConsumerActive`.
- `dots/.config/quickshell/ii/modules/common/widgets/WorldMap.qml` & `WorldMapDots.js` — `Canvas` only repaints on load/resize/color change, not per frame.
- `dots/.config/quickshell/ii/modules/common/functions/fuzzysort.js` — Fast enough in V4 JS on small pre-prepared corpora.
- `detect_focal_point.py`, `least_busy_region.py`, `find_regions.py`, `text_color.py` — One-shot scripts already backed by C++ OpenCV (`cv2`) + `numpy`; not worth porting to Rust.
