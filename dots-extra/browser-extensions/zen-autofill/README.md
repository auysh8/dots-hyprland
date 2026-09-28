# Zen AutoFill Extension

Automatically fill job application web forms using your resume and the local Gemini server.

## Installation in Zen Browser / Firefox:

### Option A: Install XPI directly
1. Open Zen Browser.
2. Press `Ctrl + O` (or drag and drop `zen-autofill.xpi` into Zen).
3. Click **Add** when prompted to install the extension.

### Option B: Load Unpacked (for development)
1. Navigate to `about:debugging#/runtime/this-firefox` in Zen Browser.
2. Click **Load Temporary Add-on...**
3. Select `source/manifest.json`.

## Requirements:
* `gemini-server.service` must be running (`systemctl --user status gemini-server.service`).
* Port 8765 active at `http://127.0.0.1:8765/chat`.
