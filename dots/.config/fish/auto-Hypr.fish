# Auto start Hyprland on tty1
if test -z "$DISPLAY" ;and test "$XDG_VTNR" -eq 1
    mkdir -p ~/.cache
    # Start from home so apps launched by Hyprland (terminal, file manager, etc.)
    # don't inherit whatever directory this login shell happened to be in.
    cd $HOME
    exec start-hyprland > ~/.cache/hyprland.log 2>&1
end
