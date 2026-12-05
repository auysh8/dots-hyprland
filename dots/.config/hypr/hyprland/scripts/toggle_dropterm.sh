#!/usr/bin/env bash
# Smart Quake Dropdown Terminal Scratchpad

# Query running client matching dropterm class
client_addr=$(hyprctl clients -j | jq -r '.[] | select(.class | test("dropterm")) | .address' | head -n 1)

# Check if special:dropdown is currently visible on the focused monitor
is_open=$(hyprctl monitors -j | jq -r '.[] | select(.focused == true) | .specialWorkspace.name')

if [[ "$is_open" == "special:dropdown" ]]; then
    # Currently open -> slide away (hide)
    hyprctl dispatch 'hl.dsp.workspace.toggle_special("dropdown")'
else
    # Not open -> open special workspace
    hyprctl dispatch 'hl.dsp.workspace.toggle_special("dropdown")'
    
    if [[ -z "$client_addr" ]]; then
        # Client not running yet -> launch terminal via Hyprland dispatcher
        if command -v kitty >/dev/null 2>&1; then
            hyprctl dispatch 'hl.dsp.exec_cmd("kitty --class kitty-dropterm")'
        elif command -v ghostty >/dev/null 2>&1; then
            hyprctl dispatch 'hl.dsp.exec_cmd("ghostty --class=ghostty-dropterm")'
        elif command -v foot >/dev/null 2>&1; then
            hyprctl dispatch 'hl.dsp.exec_cmd("foot --app-id=foot-dropterm")'
        else
            hyprctl dispatch 'hl.dsp.exec_cmd("alacritty --class alacritty-dropterm")'
        fi
    else
        # Client exists -> focus it
        hyprctl dispatch 'hl.dsp.focus({ window = "class:.*dropterm.*" })'
    fi
fi
