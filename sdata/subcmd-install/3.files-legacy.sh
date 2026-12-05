# This script is meant to be sourced.
# It's not for directly running.

# shellcheck shell=bash

#####################################################################################
# MISC (For dots/.config/* but not quickshell, not fish, not Hyprland, not fontconfig)
case "${SKIP_MISCCONF}" in
  true) true;;
  *)
    for i in $(find dots/.config/ -mindepth 1 -maxdepth 1 ! -name 'quickshell' ! -name 'fish' ! -name 'hypr' ! -name 'fontconfig' -exec basename {} \;); do
#      i="dots/.config/$i"
      echo "[$0]: Found target: dots/.config/$i"
      if [ -d "dots/.config/$i" ];then install_dir__sync "dots/.config/$i" "$XDG_CONFIG_HOME/$i"
      elif [ -f "dots/.config/$i" ];then install_file "dots/.config/$i" "$XDG_CONFIG_HOME/$i"
      fi
    done
    install_dir "dots/.local/share/konsole" "${XDG_DATA_HOME}"/konsole
    ;;
esac

case "${SKIP_QUICKSHELL}" in
  true) true;;
  *)
     # Overwriting the directory while protecting dynamic runtime venv and user configs
    install_dir__sync_exclude dots/.config/quickshell "$XDG_CONFIG_HOME"/quickshell "scripts/venv" "music_settings.json"
    ;;
esac

case "${SKIP_FISH}" in
  true) true;;
  *)
    install_dir__sync_exclude dots/.config/fish "$XDG_CONFIG_HOME"/fish "conf.d"
    ;;
esac

case "${SKIP_FONTCONFIG}" in
  true) true;;
  *)
    case "$FONTSET_DIR_NAME" in
      "") install_dir__sync dots/.config/fontconfig "$XDG_CONFIG_HOME"/fontconfig ;;
      *) install_dir__sync dots-extra/fontsets/$FONTSET_DIR_NAME "$XDG_CONFIG_HOME"/fontconfig ;;
    esac;;
esac

# For Hyprland
case "${SKIP_HYPRLAND}" in
  true) true;;
  *)
    install_dir__sync dots/.config/hypr/hyprland "$XDG_CONFIG_HOME"/hypr/hyprland
    if [ -f "${XDG_CONFIG_HOME}/hypr/hyprland.conf" ]; then
      mv "${XDG_CONFIG_HOME}/hypr/hyprland.conf" "${XDG_CONFIG_HOME}/hypr/hyprland.conf.old" # disable old config
      echo 'hyprland.conf has been renamed to hyprland.conf.old. This is to allow the new lua config to load.'
    fi
    for i in hyprlock.conf ; do
      install_file__auto_backup "dots/.config/hypr/$i" "${XDG_CONFIG_HOME}/hypr/$i"
    done
    for i in hyprland.lua ; do
      case "${SKIP_HYPRLAND_ENTRY}" in
        true) true;;
        *) install_file "dots/.config/hypr/$i" "${XDG_CONFIG_HOME}/hypr/$i" ;;
      esac
    done
    for i in hypridle.conf ; do
      if [[ "${INSTALL_VIA_NIX}" == true ]]; then
        install_file__auto_backup "dots-extra/via-nix/$i" "${XDG_CONFIG_HOME}/hypr/$i"
      else
        install_file__auto_backup "dots/.config/hypr/$i" "${XDG_CONFIG_HOME}/hypr/$i"
      fi
    done
    if [ "$OS_GROUP_ID" = "fedora" ];then
      v bash -c "printf \"# For fedora to setup polkit\nexec-once = /usr/libexec/kf6/polkit-kde-authentication-agent-1\n\" >> ${XDG_CONFIG_HOME}/hypr/hyprland/execs.conf"
    fi

    install_dir__ignore_existing "dots/.config/hypr/custom" "${XDG_CONFIG_HOME}/hypr/custom"
    ;;
esac

install_file "dots/.local/share/icons/illogical-impulse.svg" "${XDG_DATA_HOME}"/icons/illogical-impulse.svg

# Install dots/.local/bin
if [ -d "dots/.local/bin" ]; then
  install_dir "dots/.local/bin" "${XDG_BIN_HOME:-$HOME/.local/bin}"
  for bin_file in dots/.local/bin/*; do
    [ -f "$bin_file" ] && chmod +x "${XDG_BIN_HOME:-$HOME/.local/bin}/$(basename "$bin_file")" 2>/dev/null || true
  done
fi

# Setup Gemini Server venv & systemd user service
function setup_gemini_server_venv() {
  local scripts_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/scripts"
  local venv_dir="$scripts_dir/venv"
  local req_file="$scripts_dir/requirements.txt"

  if [ -f "$req_file" ] && [ ! -d "$venv_dir" ]; then
    echo -e "${STY_CYAN}[$0]: Setting up Python venv for Gemini Server...${STY_RST}"
    if command -v uv >/dev/null 2>&1; then
      try uv venv "$venv_dir" --python python3
      try uv pip install -r "$req_file" --python "$venv_dir/bin/python"
    else
      try python3 -m venv "$venv_dir"
      try "$venv_dir/bin/pip" install -r "$req_file"
    fi
  fi

  if command -v systemctl >/dev/null 2>&1; then
    try systemctl --user daemon-reload 2>/dev/null || true
    try systemctl --user enable --now gemini-server.socket 2>/dev/null || true
  fi
}
setup_gemini_server_venv

# Setup Quickshell Download Monitor native messaging host for Firefox/Zen
function setup_download_monitor_native_host() {
  local target_dir="$HOME/.mozilla/native-messaging-hosts"
  local script_path="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ii/browser-extension/native/download_monitor.py"
  mkdir -p "$target_dir"
  cat << EOF > "$target_dir/com.quickshell.downloadmonitor.json"
{
    "name": "com.quickshell.downloadmonitor",
    "description": "Quickshell Download Monitor",
    "path": "$script_path",
    "type": "stdio",
    "allowed_extensions": [
        "download-monitor@quickshell.org"
    ]
}
EOF
  chmod 644 "$target_dir/com.quickshell.downloadmonitor.json"
}
setup_download_monitor_native_host
