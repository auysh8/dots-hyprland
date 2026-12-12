#!/usr/bin/env bash

CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
CUSTOM_PATH="$(jq -r '.screenRecord.savePath // empty' "$CONFIG_FILE" 2>/dev/null || true)"
RECORDING_DIR="${CUSTOM_PATH:-${XDG_VIDEOS_DIR:-$HOME/Videos}}"

getdate() {
    date '+%Y-%m-%d_%H.%M.%S'
}
getaudioinput() {
    local sink monitor_source
    sink="$(pactl get-default-sink 2>/dev/null || true)"
    monitor_source="${sink}.monitor"
    if [[ -n "$sink" ]] && pactl list short sources 2>/dev/null | awk -v source="$monitor_source" '$2 == source { found=1 } END { exit !found }'; then
        printf '%s\n' "$monitor_source"
    else
        pactl get-default-source 2>/dev/null || true
    fi
}
getactivemonitor() {
    hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' | head -n1
}

for tool in wf-recorder notify-send; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        printf 'Required command not found: %s\n' "$tool" >&2
        exit 127
    fi
done

if ! mkdir -p "$RECORDING_DIR" 2>/dev/null || [[ ! -w "$RECORDING_DIR" ]]; then
    configured_dir="$RECORDING_DIR"
    RECORDING_DIR="${XDG_VIDEOS_DIR:-$HOME/Videos}"
    if ! mkdir -p "$RECORDING_DIR" 2>/dev/null || [[ ! -w "$RECORDING_DIR" ]]; then
        notify-send "Recording failed" "Cannot write to the configured folder or $RECORDING_DIR" -a 'Recorder' >/dev/null 2>&1 &
        printf 'Cannot write to recording folders: %s and %s\n' "$configured_dir" "$RECORDING_DIR" >&2
        exit 1
    fi
    notify-send "Using Videos folder" "The configured folder is unavailable: $configured_dir" -a 'Recorder' >/dev/null 2>&1 &
fi
cd "$RECORDING_DIR" || exit

# parse --region <value> without modifying $@ so other flags like --fullscreen still work
ARGS=("$@")
MANUAL_REGION=""
SOUND_FLAG=0
FULLSCREEN_FLAG=0
for ((i=0;i<${#ARGS[@]};i++)); do
    if [[ "${ARGS[i]}" == "--region" ]]; then
        if (( i+1 < ${#ARGS[@]} )); then
            MANUAL_REGION="${ARGS[i+1]}"
        else
            notify-send "Recording cancelled" "No region specified for --region" -a 'Recorder' & disown
            exit 1
        fi
    elif [[ "${ARGS[i]}" == "--sound" ]]; then
        SOUND_FLAG=1
    elif [[ "${ARGS[i]}" == "--fullscreen" ]]; then
        FULLSCREEN_FLAG=1
    fi
done

if pgrep -x wf-recorder >/dev/null; then
    notify-send "Recording stopped" "Saved to $RECORDING_DIR" -a 'Recorder' >/dev/null 2>&1 &
    pkill -INT -x wf-recorder
    exit 0
else
    stamp="$(getdate)"
    output="$RECORDING_DIR/recording_${stamp}.mp4"
    audio_args=()
    if [[ $SOUND_FLAG -eq 1 ]]; then
        audio_source="$(getaudioinput)"
        if [[ -n "$audio_source" ]]; then
            audio_args+=("--audio=$audio_source")
        else
            notify-send "Recording without audio" "No default PulseAudio/PipeWire source was found." -a 'Recorder' >/dev/null 2>&1 &
        fi
    fi
    if [[ $FULLSCREEN_FLAG -eq 1 ]]; then
        monitor="$(getactivemonitor)"
        monitor_args=()
        [[ -z "$monitor" ]] || monitor_args=(-o "$monitor")
        notify-send "Starting screen recording" "$(basename "$output")" -a 'Recorder' >/dev/null 2>&1 &
        wf-recorder "${monitor_args[@]}" --pixel-format yuv420p -f "$output" "${audio_args[@]}"
    else
        # If a manual region was provided via --region, use it; otherwise run slurp as before.
        if [[ -n "$MANUAL_REGION" ]]; then
            region="$MANUAL_REGION"
        else
            if ! region="$(slurp 2>&1)"; then
                notify-send "Recording cancelled" "Selection was cancelled" -a 'Recorder' >/dev/null 2>&1 &
                exit 1
            fi
        fi

        notify-send "Starting region recording" "$(basename "$output")" -a 'Recorder' >/dev/null 2>&1 &
        wf-recorder --pixel-format yuv420p -f "$output" --geometry "$region" "${audio_args[@]}"
    fi
fi
