#!/usr/bin/env bash
set -euo pipefail

# Secure temporary image in user-private runtime directory
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
temp_img=$(mktemp --suffix=.png "${RUNTIME_DIR}/snip_XXXXXX")
chmod 600 "$temp_img"
trap 'rm -f "$temp_img"' EXIT INT TERM

# 1. Region selection (graceful abort on Esc)
if ! geom="$(slurp 2>/dev/null)" || [ -z "$geom" ]; then
    exit 0
fi

# 2. Capture screenshot to secure temp file
if ! grim -g "$geom" "$temp_img" 2>/dev/null; then
    notify-send -u low "Screen Search" "Failed to capture selected region."
    exit 1
fi

# 3. Upload directly via the browser using lens-search.sh (same helper as ii region selector)
lens_script="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ii/scripts/images/lens-search.sh"
if [ -f "$lens_script" ]; then
    bash "$lens_script" "$temp_img"
else
    wl-copy --type image/png < "$temp_img"
    xdg-open "https://lens.google.com/" >/dev/null 2>&1 &
    notify-send -a "Google Lens" -i "accessories-screenshot" \
        "Image Copied to Clipboard" \
        "Press Ctrl+V in Google Lens to search without uploading to public hosts."
fi
