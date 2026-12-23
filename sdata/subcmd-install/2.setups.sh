# This script is meant to be sourced.
# It's not for directly running.

function prepare_systemd_user_service(){
  if [[ ! -e "/usr/lib/systemd/user/ydotool.service" ]]; then
    x sudo ln -s /usr/lib/systemd/{system,user}/ydotool.service
  fi
}

function setup_user_group(){
  if [[ -z $(getent group i2c) ]] && [[ "$OS_GROUP_ID" != "fedora" ]]; then
    # On Fedora this is not needed. Tested with desktop computer with NVIDIA video card.
    x sudo groupadd i2c
  fi

  if [[ "$OS_GROUP_ID" == "fedora" ]]; then
    x sudo usermod -aG video,input "$(whoami)"
  else
    x sudo usermod -aG video,i2c,input "$(whoami)"
  fi
}

function compile_native_helpers(){
  local cursor_cpp="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/cursor/shake-zoom.cpp"
  local cursor_bin="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/cursor/shake-zoom"
  if [[ -f "$cursor_cpp" ]] && command -v g++ >/dev/null 2>&1; then
    printf "${STY_CYAN}[$0]: Compiling shake-to-locate cursor daemon...${STY_RST}\n"
    v g++ -O3 -std=c++20 "$cursor_cpp" -o "$cursor_bin"
    v chmod +x "$cursor_bin"
  fi

  local color_cpp="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/colors/material-color-helper.cpp"
  local color_bin="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/colors/material-color-helper"
  if [[ -f "$color_cpp" ]] && command -v g++ >/dev/null 2>&1; then
    printf "${STY_CYAN}[$0]: Compiling material color helper...${STY_RST}\n"
    local webp_flags=""
    if pkg-config --exists libwebp 2>/dev/null; then
      webp_flags="$(pkg-config --libs libwebp 2>/dev/null)"
    fi
    v g++ -O3 -std=c++20 "$color_cpp" -o "$color_bin" $webp_flags -lm
    v chmod +x "$color_bin"
  fi

  local sysmon_cpp="${REPO_ROOT}/dots/.config/quickshell/ii/modules/ii/sysmon/get_processes.cpp"
  local sysmon_bin="${REPO_ROOT}/dots/.config/quickshell/ii/modules/ii/sysmon/get_processes"
  if [[ -f "$sysmon_cpp" ]] && command -v g++ >/dev/null 2>&1; then
    printf "${STY_CYAN}[$0]: Compiling sysmon process scanner...${STY_RST}\n"
    v g++ -O3 -std=c++20 "$sysmon_cpp" -o "$sysmon_bin"
    v chmod +x "$sysmon_bin"
  fi

  local monitor_cpp="${REPO_ROOT}/dots/.config/hypr/custom/scripts/monitor_devices.cpp"
  local monitor_bin="${REPO_ROOT}/dots/.config/hypr/custom/scripts/monitor_devices"
  if [[ -f "$monitor_cpp" ]] && command -v g++ >/dev/null 2>&1 && pkg-config --exists libsystemd 2>/dev/null; then
    printf "${STY_CYAN}[$0]: Compiling hardware event monitor daemon...${STY_RST}\n"
    v g++ -O3 -std=c++20 "$monitor_cpp" -o "$monitor_bin" -lsystemd
    v chmod +x "$monitor_bin"
  fi

  local gpu_cpp="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/gpu/get_gpuinfo.cpp"
  local gpu_bin="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/gpu/get_gpuinfo"
  if [[ -f "$gpu_cpp" ]] && command -v g++ >/dev/null 2>&1; then
    printf "${STY_CYAN}[$0]: Compiling GPU sysfs telemetry reader...${STY_RST}\n"
    v g++ -O3 -std=c++20 "$gpu_cpp" -o "$gpu_bin"
    v chmod +x "$gpu_bin"
  fi
}

function install_app_remover(){
  local polkit_dir="${REPO_ROOT}/sdata/polkit"
  if [[ -f "${polkit_dir}/app-remover" ]]; then
    printf "${STY_CYAN}[$0]: Installing app-remover helper and polkit policy...${STY_RST}\n"
    v sudo install -Dm755 "${polkit_dir}/app-remover" /usr/local/bin/app-remover
  fi
  if [[ -f "${polkit_dir}/org.mainstreamos.app-remover.policy" ]]; then
    v sudo install -Dm644 "${polkit_dir}/org.mainstreamos.app-remover.policy" /usr/share/polkit-1/actions/org.mainstreamos.app-remover.policy
  fi
  if [[ -f "${polkit_dir}/50-app-remover.rules" ]]; then
    v sudo install -Dm644 "${polkit_dir}/50-app-remover.rules" /etc/polkit-1/rules.d/50-app-remover.rules
  fi
}

function setup_face_id(){
  local polkit_dir="${REPO_ROOT}/sdata/polkit"
  local notify_script="${REPO_ROOT}/dots/.config/quickshell/ii/scripts/howdy/howdy-island-notify.sh"

  if [[ -f "$notify_script" ]]; then
    printf "${STY_CYAN}[$0]: Installing Face ID Dynamic Island notifier...${STY_RST}\n"
    v sudo install -o root -g root -m 755 "$notify_script" /usr/local/bin/howdy-island-notify.sh
  fi
  if [[ -f "${polkit_dir}/howdy-manager" ]]; then
    printf "${STY_CYAN}[$0]: Installing Face ID manager helper and polkit policy...${STY_RST}\n"
    v sudo install -o root -g root -m 755 "${polkit_dir}/howdy-manager" /usr/local/bin/howdy-manager
  fi
  if [[ -f "${polkit_dir}/howdy-enroll-multi.py" ]]; then
    v sudo install -o root -g root -m 755 "${polkit_dir}/howdy-enroll-multi.py" /usr/local/bin/howdy-enroll-multi.py
  fi
  if [[ -f "${polkit_dir}/org.mainstreamos.howdy-manager.policy" ]]; then
    v sudo install -o root -g root -m 644 "${polkit_dir}/org.mainstreamos.howdy-manager.policy" /usr/share/polkit-1/actions/org.mainstreamos.howdy-manager.policy
  fi

  # Optional AUR install on Arch when a camera is present
  if [[ "$OS_GROUP_ID" == "arch" ]] && [[ -e /dev/video0 ]] && ! command -v howdy >/dev/null 2>&1; then
    if command -v yay >/dev/null 2>&1; then
      printf "${STY_YELLOW}[$0]: Webcam detected. Install Howdy for Face ID unlock? (Note: python-dlib may take ~15 min to build)${STY_RST}\n"
      read -r -p "Install howdy from AUR? [y/N]: " ans || true
      if [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]]; then
        v yay -S --needed howdy
      fi
    fi
  fi

  if [[ -f /etc/howdy/config.ini ]]; then
    if grep -qE '^device_path[[:space:]]*=[[:space:]]*none' /etc/howdy/config.ini && [[ -e /dev/video0 ]]; then
      printf "${STY_CYAN}[$0]: Setting default Howdy camera to /dev/video0...${STY_RST}\n"
      v sudo sed -i 's|^device_path[[:space:]]*=[[:space:]]*none|device_path = /dev/video0|' /etc/howdy/config.ini
    fi
    v sudo sed -i 's|^timeout_notice[[:space:]]*=.*|timeout_notice = false|' /etc/howdy/config.ini
    v sudo sed -i 's|^no_confirmation[[:space:]]*=.*|no_confirmation = true|' /etc/howdy/config.ini

    if [[ -f /etc/pam.d/sudo ]] && ! grep -q 'pam_howdy\.so' /etc/pam.d/sudo && [[ -x /usr/local/bin/howdy-manager ]]; then
      printf "${STY_YELLOW}[$0]: Enable Face ID for sudo? (RGB webcams are less secure than IR cameras; password remains the fallback)${STY_RST}\n"
      read -r -p "Enable Face ID for sudo? [y/N]: " ans_sudo || true
      if [[ "${ans_sudo,,}" == "y" || "${ans_sudo,,}" == "yes" ]]; then
        v sudo /usr/local/bin/howdy-manager set-sudo-pam enable
      fi
    fi
    printf "${STY_GREEN}[$0]: Face ID is ready. Enroll your face in Settings -> Face ID (or run: sudo howdy add).${STY_RST}\n"
  fi
}

function setup_geoclue(){
  local geoclue_conf="${REPO_ROOT}/sdata/geoclue/99-beacondb.conf"
  if [[ -f "$geoclue_conf" ]]; then
    printf "${STY_CYAN}[$0]: Configuring GeoClue to use BeaconDB only...${STY_RST}\n"
    v sudo install -Dm644 "$geoclue_conf" /etc/geoclue/conf.d/99-beacondb.conf
    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet geoclue.service; then
      v sudo systemctl restart geoclue.service
    fi
  fi
}
#####################################################################################
# These python packages are installed using uv into the venv (virtual environment). Once the folder of the venv gets deleted, they are all gone cleanly. So it's considered as setups, not dependencies.
showfun install-python-packages
v install-python-packages

showfun setup_user_group
v setup_user_group

showfun compile_native_helpers
v compile_native_helpers

showfun install_app_remover
v install_app_remover

showfun setup_face_id
v setup_face_id

showfun setup_geoclue
v setup_geoclue

if [[ -d /run/systemd/system ]]; then
  if systemctl --version >/dev/null 2>&1; then
    # For Arch Linux, plocate-updatedb.timer can be enabled to keep the plocate database up-to-date.
    if [[ "$OS_GROUP_ID" == "arch" ]] && command -v plocate >/dev/null 2>&1; then
      v sudo systemctl enable plocate-updatedb.timer --now
    fi
    # For Fedora, uinput is required for the virtual keyboard to function, and udev rules enable input group users to utilize it.
    if [[ "$OS_GROUP_ID" == "fedora" ]]; then
      v bash -c "echo uinput | sudo tee /etc/modules-load.d/uinput.conf"
      v bash -c 'echo SUBSYSTEM==\"misc\", KERNEL==\"uinput\", MODE=\"0660\", GROUP=\"input\" | sudo tee /etc/udev/rules.d/99-uinput.rules'
    else
      v bash -c "echo i2c-dev | sudo tee /etc/modules-load.d/i2c-dev.conf"
    fi
    # TODO: find a proper way for enable Nix installed ydotool. When running `systemctl --user enable ydotool, it errors "Failed to enable unit: Unit ydotool.service does not exist".
    if [[ ! "${INSTALL_VIA_NIX}" == true ]]; then
      if [[ "$OS_GROUP_ID" == "fedora" ]]; then
        v prepare_systemd_user_service
      fi
      # When $DBUS_SESSION_BUS_ADDRESS and $XDG_RUNTIME_DIR are empty, it commonly means that the current user has been logged in with `su - user` or `ssh user@hostname`. In such case `systemctl --user enable <service>` is not usable. It should be `sudo systemctl --machine=$(whoami)@.host --user enable <service>` instead.
      if [[ ! -z "${DBUS_SESSION_BUS_ADDRESS}" ]]; then
        v systemctl --user enable ydotool --now
      else
        v sudo systemctl --machine=$(whoami)@.host --user enable ydotool --now
      fi
    fi
    v sudo systemctl enable bluetooth --now
  else
    echo -e "${STY_RED}Systemd detected, but the systemctl command is unavailable.${STY_RST}"
    pause
  fi
elif [[ -f /run/openrc/softlevel ]]; then
  if openrc --version >/dev/null 2>&1; then
    v sudo mkdir -p /etc/modules-load.d
    v bash -c "printf '%s\n' i2c-dev | sudo tee /etc/modules-load.d/i2c-dev.conf"
    if [[ -f /etc/conf.d/modules ]]; then
      v sudo sed -i '/^modules=i2c-dev$/d' /etc/conf.d/modules
    fi
    v sudo rc-update add modules boot
    v sudo rc-update add ydotool default
    v sudo rc-update add bluetooth default

    x sudo rc-service ydotool start
    x sudo rc-service bluetooth start
  else
    echo -e "${STY_RED}OpenRC detected, but the openrc command is unavailable.${STY_RST}"
    pause
  fi
elif [[ ! -z $(dinitctl --version 2>/dev/null) ]]; then
  # Modules loading
  v bash -c "echo i2c-dev | sudo tee -a /etc/modules"
  v bash -c "echo -e '-- Fix user Ydotool not working\nhl.env(\"YDOTOOL_SOCKET\", \"/tmp/.ydotool_socket\")' | tee -a \$HOME/.config/hypr/custom/env.lua"
  v bash -c "echo -e 'type = process\ncommand = /usr/bin/ydotoold\nlogfile = /var/log/dinit/ydotool.log\ndepends-on = dbus\nsmooth-recovery = true' | sudo tee /etc/dinit.d/ydotool"
  
  # Quick check for services to avoid "service already enabled" error"
  # System services
  for srv in userspawn bluetoothd ydotool; do
    if [ ! -e "/etc/dinit.d/boot.d/$srv" ]; then
      v sudo dinitctl enable "$srv"
    fi
  done

  # User services
  for usrv in pipewire wireplumber pipewire-pulse; do
    if [ ! -e "$HOME/.config/dinit.d/boot.d/$usrv" ]; then
      v dinitctl --user enable "$usrv"
    fi
  done
  
else
  printf "${STY_RED}"
  printf "====================INIT SYSTEM NOT FOUND====================\n"
  printf "${STY_RST}"
  pause
fi

if [[ "$OS_GROUP_ID" == "gentoo" ]]; then
  v sudo chown -R $(whoami):$(whoami) ~/.local/
fi

v gsettings set org.gnome.desktop.interface font-name 'Sora 10.5'
v gsettings set org.gnome.desktop.interface document-font-name 'Readex Pro 11'
v gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrainsMono Nerd Font 10'
v gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
v gsettings set org.gnome.desktop.wm.preferences button-layout ':'
v xdg-mime default dev.noctalia.luciole.desktop inode/directory
v xdg-mime default com.interversehq.qView.desktop image/png image/jpeg image/webp image/gif image/bmp image/avif image/heif image/svg+xml image/tiff image/x-icns
v xdg-mime default org.gnome.Showtime.desktop video/mp4 video/x-matroska video/webm video/quicktime video/x-msvideo video/ogg
v xdg-mime default org.gnome.FileRoller.desktop application/zip application/x-tar application/gzip application/x-bzip2 application/x-xz application/x-7z-compressed application/vnd.rar application/zstd
v xdg-mime default org.pwmt.zathura.desktop application/pdf
v kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle Darkly
