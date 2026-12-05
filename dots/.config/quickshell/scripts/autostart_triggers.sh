#!/bin/bash

SCRIPT_DIR="$HOME/.config/quickshell/scripts"

# Kill existing instances to prevent duplicates
pkill -f "check_updates.sh"
pkill -f "watch_downloads" 2>/dev/null || true

# Start scripts in background
bash "$SCRIPT_DIR/check_updates.sh" &

echo "Island Automation Scripts Started."
