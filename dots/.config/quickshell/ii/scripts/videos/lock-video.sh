#!/usr/bin/env bash
# Keep the mpvpaper live wallpaper in sync with the Quickshell lock screen.
#
# While locked, mpvpaper should play background.lockWall when it is a video.
# When lockWall is empty (or points at the desktop wallpaper) the desktop video
# is kept. On unlock the desktop wallpaper is restored: a video restarts
# mpvpaper, a still image stops it.
#
# Usage: lock-video.sh lock|unlock

set -u

CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
LIVE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/live-wallpaper.sh"
VIDEO_OPTS="no-audio loop hwdec=auto profile=fast scale=bilinear interpolation=no dither-depth=no deband=no panscan=1.0 video-scale-x=1.0 video-scale-y=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no"

is_video() {
    case "${1##*.}" in
        mp4|webm|mkv|avi|mov) return 0 ;;
        *) return 1 ;;
    esac
}

monitors() {
    local json
    json="$(hyprctl monitors -j 2>/dev/null)" || {
        hyprctl monitors 2>/dev/null | awk '/^Monitor/ { print $2 }'
        return
    }
    printf '%s' "$json" | jq -r '.[].name' 2>/dev/null || \
        hyprctl monitors 2>/dev/null | awk '/^Monitor/ { print $2 }'
}

stop_video() {
    pkill -x -9 mpvpaper 2>/dev/null || true
    rm -f /tmp/mpvpaper-*.sock 2>/dev/null || true
}

start_video() {
    local path="$1" monitor
    stop_video
    for monitor in $(monitors); do
        [ -z "$monitor" ] && continue
        mpvpaper -p -a MAX -o "$VIDEO_OPTS" "$monitor" "$path" >/dev/null 2>&1 &
        sleep 0.1
    done
}

action="${1:-}"
[ -f "$CONFIG_FILE" ] || exit 0

lock_wall="$(jq -r '.background.lockWall // ""' "$CONFIG_FILE" 2>/dev/null)"
desktop_wall="$(jq -r '.background.wallpaperPath // ""' "$CONFIG_FILE" 2>/dev/null)"

target=""
case "$action" in
    lock)
        if is_video "$lock_wall"; then
            target="$lock_wall"
        elif is_video "$desktop_wall" && { [ -z "$lock_wall" ] || [ "$lock_wall" = "$desktop_wall" ]; }; then
            # Synchronized live wallpaper: keep the desktop video on the lock screen.
            target="$desktop_wall"
        fi
        ;;
    unlock)
        if is_video "$desktop_wall"; then
            target="$desktop_wall"
        fi
        ;;
    *)
        exit 0
        ;;
esac

if [ -n "$target" ] && is_video "$target" \
        && "$LIVE_SCRIPT" is-active "$target" 2>/dev/null; then
    # Already playing the right video? Leave it alone to avoid a flicker.
    if pgrep -af mpvpaper 2>/dev/null | grep -qF -- "$target"; then
        exit 0
    fi
    start_video "$target"
else
    stop_video
fi
