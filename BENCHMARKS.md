# Performance Benchmarks

Machine: Intel Core i3-1115G4 (2C/4T) · Arch Linux · Python 3.14.10 · ImageMagick 7.1.2 · matugen 4.2.0  
Sample image: `~/Pictures/Wallpapers/cat.png` (5.6 MB)

---

## Phase 1 — Baseline (Before Changes)

| Benchmark | Metric | Baseline (median) | Raw runs (ms) | Target / Notes |
|---|---|---:|---|---|
| `switchwall.sh`: 2x `python3 -c math.ceil` (L358–359) | Wall time | **25 ms** | 26, 24, 25, 25, 26 | Replace with `awk` / shell math |
| `switchwall.sh`: 3x separate `jq` calls (L349–353) | Wall time | **8 ms** | 8, 9, 7, 9, 7 | Combine into 1 `jq` read |
| `switchwall.sh`: `scheme_for_image.py` (L265) | Wall time | **37 ms** | 43, 34, 37 | Fast; cache by image hash if needed |
| `switchwall.sh`: `generate_colors_material.py` (L492) | Wall time | **186 ms** | 186, 182, 186 | Duplicate of `matugen` (149 ms); port to `matugen` template |
| `switchwall.sh`: `matugen image --dry-run` (L480) | Wall time | **149 ms** | 153, 149, 147 | Reference (already Rust) |
| `ResourceUsage.qml`: `get_igpuinfo.sh` (1 tick) | Wall time | **4 ms** | 4, 3, 4, 4, 3 | Gate on GPU consumer visibility |
| `ResourceUsage.qml`: `get_dgpuinfo.sh` (1 tick) | Wall time | **17 ms** | 48, 16, 17, 16, 17 | Gate on GPU consumer visibility (currently runs every tick while idle) |

---

## Phase 1 — After Changes

| Benchmark | Before (median) | After (median) | Delta | Notes |
|---|---:|---:|---:|---|
| `switchwall.sh`: math.ceil (2x `python3` → 1x `awk`) | **25 ms** | **4 ms** | **-21 ms (6.2x faster)** | Runs: 3, 4, 4, 4, 3 ms |
| `switchwall.sh`: parallax config (3x `jq` → 1x `jq`) | **8 ms** | **5 ms** | **-3 ms (1.6x faster)** | Runs: 5, 4, 5, 5, 4 ms |
| `switchwall.sh`: `generate_colors_material.py` (`--path` → `--color` from `matugen`) | **175 ms** | **54 ms** | **-121 ms (3.2x faster)** | Runs: 54, 57, 54 ms; preserves all 16 `$term` tokens & harmonization |
| `ResourceUsage.qml`: `gpuInfoProc` | **4–17 ms / tick** | **0 ms when locked** | **Eliminates locked-screen forks & overlapping restarts** | Gated on `!GlobalStates.screenLocked && !gpuInfoProc.running` |
| `shell.qml`: 5 hidden windows (`AppDrawer`, `Spotlight`, `Notes`, `KDEDrawer`, `Settings`) | Eager sync on boot | Async `LazyLoader { loading: true }` | Non-blocking startup | Verify live startup/RSS on next `qs` reload |
| `Anime.qml` & `AiChat.qml`: `Fuzzy.prepare()` | Rebuilt per keystroke | Cached `readonly property` | Zero per-keystroke allocations | Matches `Cliphist`/`Emojis`/`AppSearch` |

---

## Phase 2 — Findings & Results

| Benchmark | Before | After | Delta | Notes |
|---|---:|---:|---:|---|
| `Wallpapers.qml` thumbnail generation (`~/Pictures/Wallpapers`, 13 4K PNGs) | **770 ms** (122 ms failed Python `thumbgen.py` + 648 ms C++ `material-color-helper`) | **648 ms** (C++ `material-color-helper` directly) | **-122 ms** | `material-color-helper.cpp` already existed as a native C++ binary; `Wallpapers.qml` was trying broken Python first! No Rust rewrite needed. |


