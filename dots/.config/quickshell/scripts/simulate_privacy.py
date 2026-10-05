#!/usr/bin/env python3
"""
Simulate Privacy status (Microphone and/or Camera active, Muted, Dual) in Quickshell Dynamic Island.

Usage:
  ./simulate_privacy.py --state mic
  ./simulate_privacy.py --state mic-muted
  ./simulate_privacy.py --state cam
  ./simulate_privacy.py --state dual
  ./simulate_privacy.py --reset
"""

import sys
import os
import json
import time
import argparse
import subprocess

STATUS_FILE = "/tmp/quickshell_privacy.json"

def write_status(data):
    with open(STATUS_FILE, "w") as f:
        json.dump(data, f)

def expand_island():
    try:
        subprocess.run(["qs", "-c", "ii", "ipc", "call", "dynamicIsland", "expand", "privacy"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass

def main():
    parser = argparse.ArgumentParser(description="Quickshell Dynamic Island Privacy Simulator")
    parser.add_argument("--state", choices=["mic", "mic-muted", "cam", "dual", "idle"], default="mic", help="Privacy state to simulate")
    parser.add_argument("--mic-app", default="Discord", help="App using microphone")
    parser.add_argument("--cam-app", default="OBS Studio", help="App using camera")
    parser.add_argument("--reset", action="store_true", help="Reset privacy status to idle")
    parser.add_argument("--no-expand", action="store_true", help="Do not expand dynamic island")

    args = parser.parse_args()

    if args.reset or args.state == "idle":
        write_status({"active": False})
        print("✓ Reset privacy status to idle.")
        return

    data = {
        "active": True,
        "mic": args.state in ["mic", "mic-muted", "dual"],
        "cam": args.state in ["cam", "dual"],
        "muted": args.state == "mic-muted",
        "micApp": args.mic_app,
        "camApp": args.cam_app,
        "levels": [42.0, 78.0, 31.0] if args.state in ["mic", "dual"] else [0.0, 0.0, 0.0]
    }

    write_status(data)
    time.sleep(1.2)
    if not args.no_expand:
        expand_island()
    print(f"✓ Set privacy state to '{args.state}' (Cam: {data['cam']}, Mic: {data['mic']}, Muted: {data['muted']}).")

if __name__ == "__main__":
    main()
