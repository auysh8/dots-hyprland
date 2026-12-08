# Feature Migration TODO (`arch` Branch)

Candidate features and fixes pulled from external QML / Quickshell repos on **2026-12-06** for review before migrating to `arch`.

**Tracked Sources:**
- `upstream/main` (`end-4/dots-hyprland` @ `cbd6bd02f`)
- `end4-pc/main` (`/home/auysh/Projects/end4-pC`, `pctrade/end4-pC` @ `fdbcc08`)
- `mainstream/mainstream` (`MainstreamOS/dots-hyprland` @ `0c745fabc`, v4.1.2)
- `quickshell` (`/home/auysh/Projects/quickshell`, `StatIndet/quickshell` @ `fc1d5fa`)

> **Review guide:** Mark items `[x]` to migrate, or remove / mark `skip` for anything you don't want on `arch`.

---

## Phase 1 — Quick Bugfixes & Reliability Wins (Low Risk)

- [x] **Google Lens upload fix in `regionSelector`** *(Source: `upstream/main` `cbd6bd02f`)*
  - **What to expect:** Fixes broken reverse-image search (`uguu.se` shut down) by letting the browser upload the snipped image directly to Google Lens.

- [x] **QR Code Scan Snip in `regionSelector`** *(Source: `end4-pC` PR #242 `927bfc0`)*
  - **What to expect:** Adds a QR-scan action to the region selector toolbar — drag over any QR code on screen to decode and copy its content immediately (uses `ZXingReader` with `zbarimg` fallback).

- [x] **Screenshot clipboard `image/png` MIME fix** *(Source: `end4-pC` `6de2c5f`)*
  - **What to expect:** Snipped screenshots reliably register with `image/png` MIME type so pasting into Discord, browsers, and chat apps works every time.

- [ ] **Overview fullscreen gaming & special-workspace focus fixes** *(Skipped / mostly N/A on `arch` — `Overview.qml` already unloads when closed)*

- [x] **MPRIS duplicate player grouping** *(Source: `end4-pC` PR #237 `5b771e8`)*
  - **What to expect:** Eliminates duplicate browser/media player entries appearing side-by-side in media controls.

- [ ] **`paru` fallback in `Updates.qml`** *(Optional — `arch` currently counts official repo updates only via `checkupdates`)*

- [x] **Consistent touchpad scrolling (`TouchpadScrollArea.qml`)** *(Source: `end4-pC` PR #220 `60d1bd3`)*
  - **What to expect:** Smooth, consistent 1:1 touchpad scrolling across Quickshell layers/popups/lists using Wayland `pixelDelta`, with proper nested scroll chaining and preserved smooth mouse-wheel animation.

- [x] **Atomic config & thumbnail writes** *(Source: `end4-pC` PR #182 `3cb3d72`, PR #157 `520733e`)*
  - **What to expect:** Prevents corrupted `config.json` or half-written wallpaper thumbnails if Quickshell reloads or crashes mid-write.

---

## Phase 2 — Dynamic Island & Media Upgrades

- [ ] **3D Flipping Media Cover Art (`FlippingMediaCover.qml`)** *(Source: `StatIndet/quickshell` `0a975b6`, `c981ac8`)*
  - **What to expect:** Album art in `DynamicIsland` (`MediaPage.qml`) performs a directional 3D card-flip with overshoot and settle animation whenever tracks change.

- [ ] **Scrolling Track Labels (`ScrollingLabel.qml`)** *(Source: `StatIndet/quickshell` `d6f581d`)*
  - **What to expect:** Long song titles and artist names smoothly marquee-scroll across the Dynamic Island, bar media pill, and lock screen instead of truncating with `...`.

- [ ] **Compact Media Spectrum (`MediaSpectrum.qml`)** *(Source: `StatIndet/quickshell` `e498b0b`)*
  - **What to expect:** A lightweight, clean audio-reactive equalizer bar inside the Dynamic Island media view.

- [ ] **Shared Cover Art Cache (`CoverArtSource.qml`) & YouTube Polish** *(Source: `mainstream` `6011be910`, `13e666f80`, `00f47e6f7`)*
  - **What to expect:** Track cover art is fetched once and shared across Bar, Dynamic Island, Sidebar, and Background widgets. YouTube gets higher-res artwork, properly cropped Shorts thumbnails, and optional synced captions.

- [ ] **Dynamic Island 4-day Weather Forecast & Notification "Clear All" + Smart Links** *(Source: `mainstream` `a5bc3fe09`, `954f0e183`, `1f817f3cf`)*
  - **What to expect:** Weather panel in the Island shows a 4-day forecast, notifications panel gains a one-click "Clear all" button, and desktop/Island notifications for YouTube/Reddit/X get direct "Open link" buttons.

---

## Phase 3 — Dock & Launcher Upgrades

- [ ] **Dock Tooltips, Scroll-to-Cycle & Sharper Window Previews** *(Source: `end4-pC` PR #263 `a28f6f7`, PR #260 `7538c66`)*
  - **Files:** `DockTooltip.qml`, `SmoothScreencopyView.qml`, `DockMagnify.qml`
  - **What to expect:** Hovering dock icons shows smooth dock-styled app name tooltips that don't clash with window previews; scrolling over an icon cycles its windows; Dock and Overview thumbnails render noticeably sharper with a focus ring around the active window.

- [ ] **Launcher Omni-Search** *(Source: `end4-pC` PR #267 `8bb2873`, PR #268 `4259e56`, PR #269 `fdbcc08`)*
  - **Files:** `services/LauncherSearch.qml`, `scripts/super_menu_helper.py`
  - **What to expect:** Overview search expands into a Spotlight/Raycast-style universal search returning **local files**, **browser history**, **direct URLs**, and optional **AI / Spotify** results — each source opt-in via Settings toggles.

---

## Phase 4 — Wallpapers, Live Wallpaper & Desktop Widgets

- [ ] **Live Wallpaper Controls & Power Rules (`LiveWallpaper.qml`)** *(Source: `end4-pC` PR #210 `a837ef7`)*
  - **What to expect:** Play/pause your video wallpaper (`mpvpaper`) from a bar widget or Quick Settings toggle, plus automatic pause rules (e.g., on battery or when a fullscreen app is open) to save CPU/GPU.

- [ ] **Wallhaven Browser in `wallpaperSelector`** *(Source: `end4-pC` PR #165 `dc2ca26`)*
  - **Files:** `WallhavenSearch.qml`, `WallhavenSearchGrid.qml`, `WallhavenSettingsPopup.qml`
  - **What to expect:** Browse, search, and filter Wallhaven (categories, purity, resolution) directly inside your wallpaper selector with one-click download and apply.

- [ ] **Per-Monitor Wallpapers (`MonitorWallpapers.qml`)** *(Source: `mainstream`)*
  - **What to expect:** Set and persist independent wallpapers for each connected monitor.

- [ ] **Multi-Wall / Collage Mode & Centered Wallpaper** *(Source: `end4-pC` `MultipleWalls.qml`, `CenteredWallpaper.qml`, `Collage.qml`)*
  - **What to expect:** Arrange multiple wallpapers in a split/collage layout on the desktop or use a framed centered wallpaper mode with drag-and-drop editing.

- [ ] **New Desktop Widgets (`DailyClock`, `CustomTextWidget`, `ImageCardWidget`, `StickerWidget`)** *(Source: `end4-pC`)*
  - **What to expect:** New clean daily clock style, custom text/quote widget with bundled handwriting fonts (Caveat, Pacifico, Kalam, etc.), and draggable photo cards / transparent PNG stickers on your desktop.

- [ ] **4 Shader Audio Visualizers (`aurora`, `dots`, `mirror`, `ring`)** *(Source: `end4-pC` PR #151 `73d3c00`)*
  - **What to expect:** Four new GPU-accelerated fragment shader audio visualizers for the desktop visualizer widget.

- [ ] **Animated Liquid Metric Cards (`SystemLiquidMetricCard.qml`)** *(Source: `StatIndet/quickshell` `fc1d5fa`, `ae32855`)*
  - **What to expect:** System resource cards (CPU/RAM/GPU/Battery) rendered with a smooth animated layered ocean-wave liquid fill inside rounded cards (for `sysmon` or desktop `ResourcesWidget`).

---

## Phase 5 — Audio, Network & System Controls

- [ ] **Built-in Audio Equalizer (`modules/ii/equalizer/`, `scripts/eq/equalizer.sh`)** *(Source: `end4-pC`)*
  - **What to expect:** Full multi-band graphic EQ popup/view directly in Quickshell with presets and an auto-service that switches EQ profiles per output device or app.

- [ ] **Smart Audio Device Icons (`AudioDeviceIcon.js`)** *(Source: `StatIndet/quickshell` `46bc2f4`)*
  - **What to expect:** Bar, OSD, and volume mixer distinguish wireless earbuds, over-ear headphones, speakers, HDMI, etc., instead of showing one generic speaker icon.

- [ ] **VPN Quick Toggle & Manager Dialog (`Vpn.qml`, `VpnDialog.qml`, `AndroidVpnToggle.qml`)** *(Source: `end4-pC`)*
  - **What to expect:** Dedicated VPN quick toggle tile in Right Sidebar + profile picker dialog to connect/disconnect NetworkManager, WireGuard, or OpenVPN profiles in one click.

- [ ] **AI Usage Tracker in Bar (`ClaudeUsage.qml`, `CodexUsage.qml`, `bar/AiUsage.qml`)** *(Source: `end4-pC`)*
  - **What to expect:** Compact bar icons + hover popup showing live Claude Code and Codex quota/usage (individually toggleable).

- [ ] **LocalSend & Calendar Events Services** *(Source: `mainstream` `LocalSend.qml`, `CalendarEvents.qml`)*
  - **What to expect:** Quick LocalSend sharing status/receiver integration in the shell and local/synced calendar events displayed in your calendar widget.

---

## Phase 6 — Theming, Settings & Configurators

- [ ] **Named Color Schemes (`ColorSchemes.qml`, `named_scheme.py`)** *(Source: `end4-pC`)*
  - **What to expect:** One-click switching between curated static themes (Catppuccin, Dracula, Gruvbox, Nord, TokyoNight, RosePine, Everforest, OneDark) as an alternative to wallpaper-derived Material You colors.

- [ ] **Icon Theme Manager (`icon-theme-manager.sh`, `icon-theme-worker.py`)** *(Source: `end4-pC` PR #223 `cacaf50`)*
  - **What to expect:** Manage and dynamically recolor Papirus, Tela, and Qogir icon themes to match your active shell color palette.

- [ ] **Global Settings Search** *(Source: `mainstream` `19a1bdb33` / `end4-pC` `SettingsSearchIndex.qml`)*
  - **What to expect:** A search bar in Settings that instantly locates any toggle, slider, or dropdown choice across every settings page without browsing tabs.

- [ ] **Hyprland Monitor & Idle Configurators** *(Source: `end4-pC` `monitor_configurator.py`, `hypridleconfigurator.py`)*
  - **What to expect:** Visual UI in Settings to adjust monitor resolution, refresh rate, scale, layout, and idle/lock/suspend timeouts without editing config files by hand.

- [ ] **Global UI & App Font Size Scaling** *(Source: `mainstream` `15cf3b51f`)*
  - **What to expect:** Sliders in Settings to scale Quickshell UI text size and application font size globally.
