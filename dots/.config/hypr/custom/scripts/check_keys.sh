#!/bin/bash

# Enable Bash builtin sleep to avoid external /usr/bin/sleep subprocesses
enable -f sleep sleep 2>/dev/null || true

LOG_FILE="/tmp/qs_popup.log"
touch "$LOG_FILE"

# --- 1. Locate LED files using Bash globbing (zero forks) ---
caps_leds=(/sys/class/leds/*capslock*/brightness)
num_leds=(/sys/class/leds/*numlock*/brightness)
CAPS_PATH="${caps_leds[0]}"
NUM_PATH="${num_leds[0]}"

# Warn if not found
if [ ! -f "$CAPS_PATH" ]; then echo "ERRO: Caps Lock LED not found in /sys/class/leds"; fi
if [ ! -f "$NUM_PATH" ]; then echo "ERRO: Num Lock LED not found in /sys/class/leds"; fi

echo "Monitorando via LED (Kernel)..."
echo "Caps Path: $CAPS_PATH"
echo "Num Path: $NUM_PATH"

# Function to read state (0 or 1) using pure Bash built-in read (zero forks)
get_led_state() {
    local -n _state_ref=$2
    if [[ -n "$1" && -r "$1" ]]; then
        read -r _state_ref < "$1" 2>/dev/null || _state_ref="0"
    else
        _state_ref="0"
    fi
}

# --- 2. Initial State ---
LAST_CAPS="0"
LAST_NUM="0"
get_led_state "$CAPS_PATH" LAST_CAPS
get_led_state "$NUM_PATH" LAST_NUM

# --- 3. Monitoring Loop ---
CUR_CAPS=""
CUR_NUM=""
while true; do
    get_led_state "$CAPS_PATH" CUR_CAPS
    get_led_state "$NUM_PATH" CUR_NUM

    # Check CAPS LOCK
    if [ "$CUR_CAPS" != "$LAST_CAPS" ]; then
        if [ "$CUR_CAPS" == "1" ]; then MSG="ON"; else MSG="OFF"; fi
        # Write to log for Quickshell
        echo "toggle|CAPS⇪|$MSG|generic|caps" >> "$LOG_FILE"
        LAST_CAPS="$CUR_CAPS"
    fi

    # Check NUM LOCK
    if [ "$CUR_NUM" != "$LAST_NUM" ]; then
        if [ "$CUR_NUM" == "1" ]; then MSG="ON"; else MSG="OFF"; fi
        echo "toggle|NUM ①|$MSG|generic|num" >> "$LOG_FILE"
        LAST_NUM="$CUR_NUM"
    fi

    sleep 0.5
done

