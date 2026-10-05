#!/usr/bin/env python3
"""
Simulate downloads in Quickshell Dynamic Island without actually downloading anything.

Usage:
  # Animate a live download from 0% -> 100% and auto-expand Dynamic Island:
  ./simulate_download.py

  # Hold at 65% so you can inspect the UI:
  ./simulate_download.py --hold 65

  # Test completed state:
  ./simulate_download.py --state completed

  # Test interrupted/error state:
  ./simulate_download.py --state interrupted

  # Reset/idle state:
  ./simulate_download.py --reset
"""

import sys
import os
import json
import time
import argparse
import subprocess

STATUS_FILE = "/tmp/quickshell_downloads.json"

def write_status(data):
    with open(STATUS_FILE, "w") as f:
        json.dump(data, f)

def expand_island():
    try:
        subprocess.run(["qs", "-c", "ii", "ipc", "call", "dynamicIsland", "expand", "download"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass

def show_popup(title, message, category="download", action="complete"):
    try:
        payload = json.dumps({
            "type": "good",
            "title": title,
            "message": message,
            "category": category,
            "action": action
        })
        subprocess.run(["qs", "-c", "ii", "ipc", "call", "dynamicIsland", "showJson", payload], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass

def main():
    parser = argparse.ArgumentParser(description="Quickshell Dynamic Island Download Simulator")
    parser.add_argument("--filename", default="Hyprland-Master-Release.iso", help="Mock filename")
    parser.add_argument("--hold", type=float, help="Hold at specific percentage (e.g. 65) until Ctrl+C")
    parser.add_argument("--state", choices=["active", "completed", "interrupted", "paused"], default="active", help="Mock download status")
    parser.add_argument("--reset", action="store_true", help="Reset download state to idle")
    parser.add_argument("--no-expand", action="store_true", help="Don't auto-expand the dynamic island")
    args = parser.parse_args()

    if args.reset:
        write_status({"active": False, "status": "idle"})
        print("✓ Reset download status to idle.")
        return

    if args.state in ["completed", "interrupted", "paused"]:
        data = {
            "active": True,
            "filename": args.filename,
            "progress": 1.0 if args.state == "completed" else 0.42,
            "count": 1,
            "speed": "" if args.state == "completed" else "0 KB/s",
            "status": args.state,
            "downloadedSize": "1.0 GB" if args.state == "paused" else "2.4 GB",
            "totalSize": "2.4 GB"
        }
        write_status(data)
        time.sleep(1.2)
        if not args.no_expand:
            expand_island()
        print(f"✓ Set download state to '{args.state}'. Press Ctrl+C to stop and reset.")
        try:
            while True:
                write_status(data)
                time.sleep(0.3)
        except KeyboardInterrupt:
            write_status({"active": False, "status": "idle"})
            print("\n✓ Reset download status to idle.")
        return

    if args.hold is not None:
        p = max(0.0, min(100.0, args.hold)) / 100.0
        data = {
            "active": True,
            "filename": args.filename,
            "progress": p,
            "count": 1,
            "speed": "18.5 MB/s",
            "status": "active",
            "downloadedSize": f"{p * 2.4:.1f} GB",
            "totalSize": "2.4 GB",
            "eta": f"{max(1, int((1-p)*80))}s"
        }
        write_status(data)
        time.sleep(1.2)
        if not args.no_expand:
            expand_island()
        print(f"✓ Holding download at {int(p*100)}% ({args.filename}). Press Ctrl+C to stop and reset.")
        try:
            while True:
                write_status(data)
                time.sleep(0.3)
        except KeyboardInterrupt:
            write_status({"active": False, "status": "idle"})
            print("\n✓ Reset download status to idle.")
        return

    # Progressive animated simulation
    print("▶ Starting live download simulation...")
    write_status({
        "active": True,
        "filename": args.filename,
        "progress": 0.05,
        "count": 1,
        "speed": "22.4 MB/s",
        "status": "active",
        "downloadedSize": "0.1 GB",
        "totalSize": "2.4 GB",
        "eta": "1m 45s"
    })
    time.sleep(1.2)
    if not args.no_expand:
        expand_island()

    try:
        for p in range(10, 101, 5):
            spd = f"{(100 - p) * 0.18 + 8.2:.1f} MB/s" if p < 100 else ""
            st = "completed" if p == 100 else "active"
            sec = max(1, int((100 - p) * 1.1))
            eta_str = f"{sec//60}m {sec%60}s" if sec > 60 else f"{sec}s"
            write_status({
                "active": p < 100,
                "filename": args.filename,
                "progress": p / 100.0,
                "count": 1,
                "speed": spd,
                "status": st,
                "downloadedSize": f"{(p/100.0)*2.4:.1f} GB",
                "totalSize": "2.4 GB",
                "eta": eta_str if p < 100 else ""
            })
            time.sleep(0.4)

        show_popup("Download Finished", args.filename, "download", "complete")
        print(f"✓ Download finished! Completion popup triggered.")
        time.sleep(3.0)
    except KeyboardInterrupt:
        pass
    finally:
        write_status({"active": False, "status": "idle"})
        print("✓ Reset download status to idle.")

if __name__ == "__main__":
    main()
