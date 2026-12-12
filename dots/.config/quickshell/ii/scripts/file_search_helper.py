#!/usr/bin/env python3
"""Helper script for launcher local file & folder fuzzy search (with "/" prefix)."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HOME = str(Path.home())

SHORTCUT_DIRS = {
    "home": HOME,
    "tmp": "/tmp",
    "documents": os.path.join(HOME, "Documents"),
    "desktop": os.path.join(HOME, "Desktop"),
    "downloads": os.path.join(HOME, "Downloads"),
    "pictures": os.path.join(HOME, "Pictures"),
    "music": os.path.join(HOME, "Music"),
    "videos": os.path.join(HOME, "Videos"),
    "config": os.path.join(HOME, ".config"),
}


def notify(title: str, body: str, icon: str = "system-file-manager", app_name: str = "Shell") -> None:
    try:
        subprocess.Popen(
            ["notify-send", "-a", app_name, "-i", icon, title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


def make_file_entry(path_str: str) -> dict | None:
    try:
        p = Path(path_str)
        if not p.exists():
            return None
        is_dir = p.is_dir()
        abs_path = str(p.resolve() if not p.is_symlink() else p)
        display_name = abs_path if abs_path in ("/", "/home", "/tmp", "/mnt") else p.name or abs_path
        return {
            "path": abs_path,
            "name": display_name,
            "is_dir": is_dir,
            "comment": f"{abs_path} — Open folder" if is_dir else f"{abs_path} — Reveal in file manager",
            "verb": "Open" if is_dir else "Reveal",
        }
    except Exception:
        return None


def search_files(raw_query: str) -> list[dict]:
    q = raw_query.strip()
    if not q.startswith("/"):
        return []

    results: list[dict] = []
    seen: set[str] = set()

    def add_path(p_str: str) -> None:
        norm = os.path.normpath(p_str)
        if norm in seen:
            return
        entry = make_file_entry(norm)
        if entry:
            seen.add(norm)
            results.append(entry)

    stripped = q.lstrip("/").strip()

    if stripped == "":
        for d in [HOME, "/home", "/tmp", os.path.join(HOME, "Documents"), os.path.join(HOME, "Downloads"), os.path.join(HOME, "Desktop")]:
            add_path(d)
        return results

    low = stripped.lower()
    if low in SHORTCUT_DIRS:
        if os.path.exists(q):
            add_path(q)
        add_path(SHORTCUT_DIRS[low])

    expanded = os.path.expanduser("~" + q) if not os.path.exists(q) and os.path.exists(os.path.expanduser("~" + q)) else q
    if os.path.exists(expanded):
        add_path(expanded)
        if os.path.isdir(expanded):
            try:
                children = sorted(
                    os.listdir(expanded),
                    key=lambda name: (not os.path.isdir(os.path.join(expanded, name)), name.lower()),
                )
                for child in children:
                    if child.startswith("."):
                        continue
                    add_path(os.path.join(expanded, child))
                    if len(results) >= 12:
                        break
            except Exception:
                pass

    for candidate_path in (q, os.path.expanduser("~" + q)):
        parent_dir = os.path.dirname(candidate_path)
        partial_name = os.path.basename(candidate_path).lower()
        if parent_dir and os.path.isdir(parent_dir):
            try:
                children = sorted(
                    os.listdir(parent_dir),
                    key=lambda name: (
                        not name.lower().startswith(partial_name),
                        not os.path.isdir(os.path.join(parent_dir, name)),
                        name.lower(),
                    ),
                )
                for child in children:
                    if not partial_name.startswith(".") and child.startswith("."):
                        continue
                    if partial_name in child.lower():
                        add_path(os.path.join(parent_dir, child))
                        if len(results) >= 12:
                            break
            except Exception:
                pass

    if len(results) < 10 and "/" not in stripped and len(stripped) >= 2 and shutil.which("fd"):
        try:
            fd_out = subprocess.check_output(
                [
                    "fd",
                    "--follow",
                    "--max-depth",
                    "4",
                    "--max-results",
                    "12",
                    "--color",
                    "never",
                    "-i",
                    stripped,
                    HOME,
                ],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
            )
            lines = [line.strip() for line in fd_out.splitlines() if line.strip()]
            lines.sort(key=lambda p: (not os.path.isdir(p), len(p)))
            for line in lines:
                add_path(line)
                if len(results) >= 12:
                    break
        except Exception:
            pass

    return results[:12]


def open_in_file_manager(target: str) -> None:
    target = target.strip()
    if not os.path.exists(target):
        matches = search_files(target if target.startswith("/") else "/" + target)
        if matches:
            target = matches[0]["path"]
        else:
            notify("File Manager", f"Not found: {target}", "system-file-manager")
            return

    if os.path.isdir(target):
        subprocess.Popen(["xdg-open", target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return

    if shutil.which("dolphin"):
        subprocess.Popen(["dolphin", "--select", target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif shutil.which("nautilus"):
        subprocess.Popen(["nautilus", "--select", target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        subprocess.Popen(["xdg-open", os.path.dirname(target) or HOME], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(1)

    cmd = sys.argv[1]
    arg = sys.argv[2] if len(sys.argv) > 2 else ""

    if cmd == "file-search":
        print(json.dumps(search_files(arg), ensure_ascii=False))
    elif cmd == "file-open":
        open_in_file_manager(arg)
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
