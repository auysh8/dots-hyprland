#!/usr/bin/env bash
# Manage the mpvpaper live wallpaper according to the user's settings and the
# power state.
#
# The wallpaper may be a video, live playback may be disabled entirely, and it
# may be limited to AC power. This script is the single source of truth for
# "should a video be playing right now" so switchwall.sh, the lock screen and
# the Quickshell service all agree.
#
# Usage:
#   live-wallpaper.sh is-active [path]   # exit 0 if `path` should play
#   live-wallpaper.sh sync [path]        # start/stop to match the state
#   live-wallpaper.sh start [path]       # force-start (respects settings)
#   live-wallpaper.sh stop               # stop mpvpaper

set -u

CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
VIDEO_OPTS="no-audio loop hwdec=auto profile=fast scale=bilinear interpolation=no dither-depth=no deband=no panscan=1.0 video-scale-x=1.0 video-scale-y=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no"

is_video() {
    case "${1,,}" in
        *.mp4|*.webm|*.mkv|*.avi|*.mov) return 0 ;;
        *) return 1 ;;
    esac
}

cfg() {
    [ -f "$CONFIG_FILE" ] || return 0
    jq -r "$1" "$CONFIG_FILE" 2>/dev/null
}

# Laptops expose AC "online" and/or the battery "status". If no power supply
# is present (desktop) treat the machine as always plugged in.
is_plugged() {
    local p found=0
    for p in /sys/class/power_supply/*; do
        [ -d "$p" ] || continue
        found=1
        if [ -r "$p/online" ] && [ "$(cat "$p/online" 2>/dev/null)" = "1" ]; then
            return 0
        fi
        if [ -r "$p/status" ]; then
            case "$(cat "$p/status" 2>/dev/null)" in
                Charging|Full) return 0 ;;
            esac
        fi
    done
    [ "$found" = "0" ] && return 0
    return 1
}

# Should the given wallpaper be playing as a live video right now?
allowed_for() {
    local path="$1" enable only
    is_video "$path" || return 1
    # Do not use jq's `//` here: it treats boolean false as "empty" and would
    # turn a disabled setting back into true.
    enable="$(cfg '.background.liveWallpaper.enable')"
    [ -z "$enable" ] && enable="true"
    [ "$enable" = "true" ] || return 1
    only="$(cfg '.background.liveWallpaper.onlyWhenCharging')"
    [ -z "$only" ] && only="false"
    if [ "$only" = "true" ]; then
        is_plugged || return 1
    fi
    return 0
}

monitors() {
    hyprctl monitors -j 2>/dev/null | jq -r '.[].name' 2>/dev/null
}

stop_video() {
    pkill -x -9 mpvpaper 2>/dev/null || true
    rm -f /tmp/mpvpaper-*.sock 2>/dev/null || true
}

running_with_path() {
    local path="$1" pid
    for pid in $(pgrep -x mpvpaper 2>/dev/null); do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -qF -- "$path"; then
            return 0
        fi
    done
    return 1
}

start_video() {
    local path="$1" monitor sock reply i
    stop_video
    for monitor in $(monitors); do
        [ -z "$monitor" ] && continue
        sock="/tmp/mpvpaper-${monitor}.sock"
        rm -f "$sock"
        mpvpaper -p -a MAX -o "$VIDEO_OPTS input-ipc-server=$sock" "$monitor" "$path" >/dev/null 2>&1 &
        sleep 0.1
    done

    # Wait until mpv reports playback so the still thumbnail can stay on screen
    # until there is a real frame (avoids a black flash when enabling live).
    if command -v socat >/dev/null 2>&1; then
        for sock in /tmp/mpvpaper-*.sock; do
            [ -S "$sock" ] || continue
            for i in $(seq 1 25); do
                reply="$(printf '%s\n' '{"command":["get_property","playback-time"]}' | socat -t 0.2 - UNIX-CONNECT:"$sock" 2>/dev/null)"
                case "$reply" in
                    *'"data":'*) break ;;
                esac
                sleep 0.1
            done
        done
    else
        sleep 0.6
    fi
}

sync_video() {
    local path="$1"
    if allowed_for "$path"; then
        if running_with_path "$path"; then
            return 0
        fi
        start_video "$path"
    else
        stop_video
    fi
}

command="${1:-sync}"
case "$command" in
    is-active)
        path="${2:-$(cfg '.background.wallpaperPath // ""')}"
        allowed_for "$path"
        ;;
    sync|start)
        path="${2:-$(cfg '.background.wallpaperPath // ""')}"
        sync_video "$path"
        # Report whether a video is actually playing now, so callers can keep
        # showing the still thumbnail when nothing could be started.
        if allowed_for "$path" && running_with_path "$path"; then
            exit 0
        fi
        exit 1
        ;;
    stop)
        stop_video
        ;;
    *)
        echo "Usage: $0 is-active|sync|start|stop [path]" >&2
        exit 2
        ;;
esac
