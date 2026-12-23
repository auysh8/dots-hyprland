#!/usr/bin/env bash
# Notify Quickshell's Dynamic Island of PAM/howdy Face ID state.
# Intended to be installed root-owned (0755) at /usr/local/bin/howdy-island-notify.sh
# and invoked by pam_exec.so in /etc/pam.d/sudo.

state="${1:-}"
case "$state" in
    scanning|verified|failed|clear) ;;
    *) exit 0 ;;
esac

log_err() {
    /usr/bin/logger -t howdy-island "$1" 2>/dev/null || true
}

# Skip over SSH / remote sessions
[ -n "${SSH_CONNECTION:-}" ] || [ -n "${SSH_TTY:-}" ] && exit 0

target_user="${PAM_USER:-${SUDO_USER:-}}"
[ -z "$target_user" ] && exit 0

# Skip silently if howdy is disabled, unconfigured, or has no model for this user
cfg="/etc/howdy/config.ini"
[ -f "$cfg" ] || exit 0
grep -qE '^device_path[[:space:]]*=[[:space:]]*/' "$cfg" || exit 0
grep -qE '^disabled[[:space:]]*=[[:space:]]*true' "$cfg" && exit 0
[ -s "/etc/howdy/models/${target_user}.dat" ] || exit 0

uid="$(id -u "$target_user" 2>/dev/null)" || exit 0
user_home="$(getent passwd "$target_user" 2>/dev/null | cut -d: -f6)"
[ -z "$user_home" ] && exit 0

runtime_dir="/run/user/${uid}"
[ -d "$runtime_dir" ] || exit 0

wl_display=""
for sock in "$runtime_dir"/wayland-*; do
    [ -S "$sock" ] || continue
    wl_display="$(basename "$sock")"
    break
done
[ -z "$wl_display" ] && exit 0

# pam_exec runs with the caller's real UID unless seteuid is set, so only use
# runuser when actually running as real UID 0.
if [ "$(id -u)" -eq 0 ]; then
    out="$(/usr/bin/timeout 1.5 /usr/bin/runuser -u "$target_user" -- /usr/bin/env -i \
        PATH=/usr/bin:/bin \
        HOME="$user_home" \
        XDG_RUNTIME_DIR="$runtime_dir" \
        WAYLAND_DISPLAY="$wl_display" \
        LC_ALL=C.UTF-8 \
        /usr/bin/qs -c ii ipc call dynamicIsland faceId "$state" 2>&1)"
else
    out="$(/usr/bin/timeout 1.5 /usr/bin/env -i \
        PATH=/usr/bin:/bin \
        HOME="$user_home" \
        XDG_RUNTIME_DIR="$runtime_dir" \
        WAYLAND_DISPLAY="$wl_display" \
        LC_ALL=C.UTF-8 \
        /usr/bin/qs -c ii ipc call dynamicIsland faceId "$state" 2>&1)"
fi
rc=$?
if [ "$rc" -ne 0 ]; then
    log_err "state=$state user=$target_user rc=$rc out=${out//$'\n'/ }"
fi

exit 0
