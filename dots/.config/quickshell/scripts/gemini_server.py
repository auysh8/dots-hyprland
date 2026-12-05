import os
import sys
import glob
import shutil
import sqlite3
import tempfile
import asyncio
import json
import time
import signal
import socket
import logging
from logging.handlers import RotatingFileHandler
from contextlib import asynccontextmanager
import subprocess
import hashlib
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives import padding
from fastapi import FastAPI, HTTPException
from fastapi.responses import StreamingResponse
from pydantic import BaseModel
from gemini_webapi import GeminiClient
from gemini_webapi.constants import AccountStatus

# Set up logging to both persistent file and stdout
LOG_DIR = os.path.expanduser("~/.local/state/quickshell")
os.makedirs(LOG_DIR, exist_ok=True)
LOG_FILE = os.path.join(LOG_DIR, "gemini_server.log")

logger = logging.getLogger("gemini_server")
logger.setLevel(logging.INFO)

file_handler = RotatingFileHandler(LOG_FILE, maxBytes=5 * 1024 * 1024, backupCount=3, encoding="utf-8")
file_formatter = logging.Formatter("[%(asctime)s] [%(levelname)s] %(message)s", datefmt="%Y-%m-%d %H:%M:%S")
file_handler.setFormatter(file_formatter)
logger.addHandler(file_handler)

# Safe console handler that ignores BrokenPipeError
class SafeStreamHandler(logging.StreamHandler):
    def emit(self, record):
        try:
            super().emit(record)
        except (BrokenPipeError, OSError):
            pass

console_handler = SafeStreamHandler(sys.stdout)
console_handler.setFormatter(file_formatter)
logger.addHandler(console_handler)

if hasattr(signal, "SIGPIPE"):
    try:
        signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    except Exception:
        pass

client = None
client_lock = asyncio.Lock()
client_initialized_at = 0.0
active_candidate_id = ""
active_candidate_label = ""
tracked_db_mtimes = {}

class ChatRequest(BaseModel):
    prompt: str
    model: str | None = None
    file_path: str | None = None

def get_chrome_password():
    for app in ["chrome", "google-chrome"]:
        try:
            res = subprocess.run(["secret-tool", "lookup", "application", app], capture_output=True, text=True, check=True)
            if res.stdout.strip():
                return res.stdout.strip()
        except Exception:
            pass
    return "peanuts"

def decrypt_chrome_cookie(enc_bytes, key):
    if not enc_bytes:
        return ""
    if enc_bytes[:3] in (b"v10", b"v11"):
        enc_bytes = enc_bytes[3:]
    try:
        cipher = Cipher(algorithms.AES(key), modes.CBC(b" " * 16))
        decryptor = cipher.decryptor()
        dec = decryptor.update(enc_bytes) + decryptor.finalize()
        unpad = padding.PKCS7(128).unpadder()
        val = unpad.update(dec) + unpad.finalize()
        # In Chrome Linux v11, the first 32 bytes are a signature/header
        if len(val) > 32 and (val[32:].startswith(b"g.a") or val[32:].startswith(b"sidts-") or val[32:].startswith(b"AK") or val[32:].startswith(b"__")):
            return val[32:].decode("utf-8", errors="replace")
        return val.decode("utf-8", errors="replace")
    except Exception as e:
        logger.debug(f"Chrome cookie decryption error: {e}")
        return ""

def extract_chrome_cookies(chrome_path: str) -> dict:
    if not chrome_path or not os.path.exists(chrome_path):
        return {}
    fd, temp_path = tempfile.mkstemp(suffix=".sqlite")
    os.close(fd)
    try:
        shutil.copy2(chrome_path, temp_path)
        conn = sqlite3.connect(temp_path)
        cursor = conn.cursor()
        cursor.execute("""
            SELECT name, encrypted_value 
            FROM cookies 
            WHERE host_key LIKE '%google.com' 
            AND name IN ('__Secure-1PSID', '__Secure-1PSIDTS', '__Secure-1PSIDCC')
            ORDER BY last_access_utc DESC
        """)
        password = get_chrome_password()
        key = hashlib.pbkdf2_hmac("sha1", password.encode("utf-8"), b"saltysalt", 1, 16)
        cookies = {}
        for name, enc in cursor.fetchall():
            if name not in cookies:
                dec = decrypt_chrome_cookie(enc, key)
                if dec:
                    cookies[name] = dec
        conn.close()
        return cookies
    except Exception as e:
        logger.error(f"Failed to read Chrome cookies from {chrome_path}: {e}")
        return {}
    finally:
        if os.path.exists(temp_path):
            os.remove(temp_path)

def get_cookie_candidates() -> list[dict]:
    """
    Dynamically scans Google Chrome browser profiles for Google Gemini authentication cookies.
    Prioritizes:
      1. Default profile
      2. Additional profiles (Profile 1, Profile 2, etc.)
    Within the same tier, sorts by last accessed timestamp descending.
    """
    candidates = []
    preferred = os.environ.get("GEMINI_PREFERRED_PROFILE", "").strip().lower()

    chrome_bases = [
        os.path.expanduser("~/.config/google-chrome"),
        os.path.expanduser("~/.config/google-chrome-beta"),
        os.path.expanduser("~/.config/google-chrome-unstable"),
        os.path.expanduser("~/.var/app/com.google.Chrome/config/google-chrome"),
    ]

    seen_dbs = set()
    for c_base in chrome_bases:
        if not os.path.isdir(c_base):
            continue

        cookie_patterns = [
            os.path.join(c_base, "*", "Cookies"),
            os.path.join(c_base, "*", "Network", "Cookies"),
        ]

        for pattern in cookie_patterns:
            for db_path in glob.glob(pattern):
                if db_path in seen_dbs:
                    continue
                seen_dbs.add(db_path)

                parts = os.path.normpath(db_path).split(os.sep)
                if len(parts) >= 2 and parts[-2] == "Network":
                    prof_name = parts[-3]
                else:
                    prof_name = parts[-2]

                if not prof_name.startswith("Default") and not prof_name.startswith("Profile"):
                    continue

                try:
                    cks = extract_chrome_cookies(db_path)
                    if cks and "__Secure-1PSID" in cks:
                        mtime_us = int(os.path.getmtime(db_path) * 1_000_000)
                        tier = 1 if prof_name == "Default" else 2
                        if preferred and preferred in prof_name.lower():
                            tier = 0

                        candidates.append({
                            "id": f"{db_path}::default",
                            "source": "chrome",
                            "label": f"Google Chrome ({prof_name})",
                            "category": "Google Chrome",
                            "tier": tier,
                            "last_accessed": mtime_us,
                            "db_path": db_path,
                            "cookies": cks,
                        })
                except Exception as e:
                    logger.debug(f"Error reading Chrome cookies from {db_path}: {e}")

    candidates.sort(key=lambda x: (x["tier"], -x["last_accessed"]))
    return candidates

def find_chrome_binary() -> str | None:
    for name in ["google-chrome-stable", "google-chrome", "chrome"]:
        p = shutil.which(name)
        if p:
            return p
    for p in [
        "/usr/bin/google-chrome-stable",
        "/usr/bin/google-chrome",
        "/opt/google/chrome/chrome",
        os.path.expanduser("~/.local/bin/google-chrome")
    ]:
        if os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return None

def silent_refresh_chrome_session(profile_name: str = "Default") -> bool:
    """
    Silently refreshes Google Gemini cookies by launching headless Chrome in the background
    to load https://gemini.google.com and let Google rotate/validate the session.
    Works whether Google Chrome is closed or actively running in GUI.
    """
    chrome_bin = find_chrome_binary()
    if not chrome_bin:
        logger.warning("Google Chrome binary not found for silent session refresh.")
        return False

    chrome_base = os.path.expanduser("~/.config/google-chrome")
    if not os.path.isdir(chrome_base):
        return False

    logger.info(f"Initiating silent background refresh for Chrome profile '{profile_name}' via headless browser...")
    singleton_lock = os.path.join(chrome_base, "SingletonLock")

    # If Chrome is not running, run headless directly on the profile directory
    if not os.path.exists(singleton_lock):
        try:
            cmd = [
                chrome_bin,
                "--headless=new",
                f"--user-data-dir={chrome_base}",
                f"--profile-directory={profile_name}",
                "--no-first-run",
                "--no-default-browser-check",
                "--disable-gpu",
                "--dump-dom",
                "https://gemini.google.com"
            ]
            res = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
            if res.returncode == 0:
                logger.info("Direct headless Chrome refresh succeeded.")
                return True
        except Exception as e:
            logger.debug(f"Direct headless Chrome execution failed: {e}")

    # If Chrome is open (or direct headless was blocked by lock), clone session state to an isolated temp profile
    temp_dir = tempfile.mkdtemp(prefix="chrome_gemini_silent_")
    try:
        dst_prof = os.path.join(temp_dir, profile_name)
        os.makedirs(dst_prof, exist_ok=True)
        src_prof = os.path.join(chrome_base, profile_name)

        for item in ["Cookies", "Preferences", "Web Data", "Login Data", "Network"]:
            s = os.path.join(src_prof, item)
            d = os.path.join(dst_prof, item)
            if os.path.isfile(s):
                shutil.copy2(s, d)
            elif os.path.isdir(s):
                shutil.copytree(s, d, dirs_exist_ok=True)

        local_state = os.path.join(chrome_base, "Local State")
        if os.path.isfile(local_state):
            shutil.copy2(local_state, os.path.join(temp_dir, "Local State"))

        cmd = [
            chrome_bin,
            "--headless=new",
            f"--user-data-dir={temp_dir}",
            f"--profile-directory={profile_name}",
            "--no-first-run",
            "--no-default-browser-check",
            "--disable-gpu",
            "--dump-dom",
            "https://gemini.google.com"
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
        if res.returncode == 0:
            temp_cookies = os.path.join(dst_prof, "Cookies")
            if os.path.isfile(temp_cookies):
                try:
                    shutil.copy2(temp_cookies, os.path.join(src_prof, "Cookies"))
                except Exception as cp_err:
                    logger.debug(f"Could not copy temp cookies back to main profile: {cp_err}")
                logger.info("Isolated headless Chrome refresh succeeded and cookies updated.")
                return True
    except Exception as e:
        logger.error(f"Isolated headless Chrome refresh failed: {e}")
    finally:
        shutil.rmtree(temp_dir, ignore_errors=True)

    return False

async def get_or_init_client(
    force_refresh: bool = False,
    require_authenticated: bool = False,
    exclude_ids: set | None = None
):
    global client, client_initialized_at, active_candidate_id, active_candidate_label, tracked_db_mtimes
    async with client_lock:
        now = time.time()
        exclude = set(exclude_ids or ())

        expired = (now - client_initialized_at) > 1800  # 30 min expiration

        # Reuse current working client if valid, authenticated, and not expired
        if client is not None and not force_refresh and not expired and active_candidate_id not in exclude:
            if not require_authenticated or getattr(client, "account_status", None) == AccountStatus.AVAILABLE:
                return client

        if expired and client is not None:
            logger.info("Client session expired (>30m). Refreshing GeminiClient...")

        if client is not None:
            try:
                await client.close()
            except Exception as close_err:
                logger.debug(f"Error closing old client: {close_err}")
            client = None

        candidates = get_cookie_candidates()
        if not candidates:
            logger.error("No Google Chrome profile with Google cookies found.")
            return None

        # Update tracked DB mtimes
        for cand in candidates:
            p = cand["db_path"]
            if p not in tracked_db_mtimes and os.path.isfile(p):
                try:
                    tracked_db_mtimes[p] = os.path.getmtime(p)
                except OSError:
                    pass

        first_initialized_client = None

        for cand in candidates:
            if cand["id"] in exclude:
                continue

            logger.info(f"Attempting Gemini session initialization with profile: {cand['label']}...")
            cks = cand["cookies"]
            try:
                new_client = GeminiClient(
                    secure_1psid=cks.get("__Secure-1PSID"),
                    secure_1psidts=cks.get("__Secure-1PSIDTS"),
                    secure_1psidcc=cks.get("__Secure-1PSIDCC"),
                    timeout=180,
                    watchdog_timeout=120,
                )
                if "__Secure-1PSIDCC" in cks:
                    new_client._cookies.set("__Secure-1PSIDCC", cks["__Secure-1PSIDCC"], domain=".google.com", secure=True)

                await new_client.init(timeout=180, watchdog_timeout=120)
                status = getattr(new_client, "account_status", None)
                logger.info(f"Candidate '{cand['label']}' status: {status}")

                if status == AccountStatus.AVAILABLE:
                    client = new_client
                    client_initialized_at = time.time()
                    active_candidate_id = cand["id"]
                    active_candidate_label = cand["label"]
                    logger.info(f"GeminiClient authenticated successfully using {cand['label']}. Status: AVAILABLE")
                    return client
                else:
                    logger.warning(f"Profile '{cand['label']}' is not AVAILABLE (status: {status}). Switching to next profile...")
                    if first_initialized_client is None:
                        first_initialized_client = (new_client, cand)
                    else:
                        await new_client.close()
            except Exception as cand_err:
                logger.warning(f"Failed to initialize client with {cand['label']}: {cand_err}")

        # If require_authenticated is True and no profile was AVAILABLE, attempt silent headless Chrome refresh
        if require_authenticated:
            logger.info("Authenticated session required (e.g. file upload). Attempting silent background refresh via headless Chrome...")
            refreshed = await asyncio.to_thread(silent_refresh_chrome_session)
            if refreshed:
                fresh_candidates = get_cookie_candidates()
                for cand in fresh_candidates:
                    if cand["id"] in exclude:
                        continue
                    cks = cand["cookies"]
                    try:
                        new_client = GeminiClient(
                            secure_1psid=cks.get("__Secure-1PSID"),
                            secure_1psidts=cks.get("__Secure-1PSIDTS"),
                            secure_1psidcc=cks.get("__Secure-1PSIDCC"),
                            timeout=180,
                            watchdog_timeout=120,
                        )
                        if "__Secure-1PSIDCC" in cks:
                            new_client._cookies.set("__Secure-1PSIDCC", cks["__Secure-1PSIDCC"], domain=".google.com", secure=True)

                        await new_client.init(timeout=180, watchdog_timeout=120)
                        status = getattr(new_client, "account_status", None)
                        logger.info(f"Post-refresh candidate '{cand['label']}' status: {status}")

                        if status == AccountStatus.AVAILABLE:
                            if first_initialized_client:
                                await first_initialized_client[0].close()
                            client = new_client
                            client_initialized_at = time.time()
                            active_candidate_id = cand["id"]
                            active_candidate_label = cand["label"]
                            logger.info(f"GeminiClient authenticated successfully after silent refresh ({cand['label']}). Status: AVAILABLE")
                            return client
                        else:
                            await new_client.close()
                    except Exception as ref_err:
                        logger.warning(f"Error initializing client after silent refresh: {ref_err}")

            if first_initialized_client:
                await first_initialized_client[0].close()
            logger.warning("No authenticated candidate profile found with AVAILABLE status even after silent refresh attempt.")
            return None

        # Fallback to first initialized client if unauthenticated requests are allowed
        if first_initialized_client:
            client, cand = first_initialized_client
            client_initialized_at = time.time()
            active_candidate_id = cand["id"]
            active_candidate_label = cand["label"]
            logger.info(f"Using fallback profile {cand['label']} (unauthenticated or limited).")
            return client

        return None

last_activity_time = time.time()
IDLE_TIMEOUT_SECONDS = 600  # 10 minutes of inactivity

async def check_idle_timeout():
    """Periodically check if the server has been idle and can exit to free RAM."""
    while True:
        try:
            await asyncio.sleep(30)
            if time.time() - last_activity_time >= IDLE_TIMEOUT_SECONDS:
                logger.info(f"Idle timeout reached ({IDLE_TIMEOUT_SECONDS}s inactive). Exiting to free RAM for systemd socket activation.")
                os.kill(os.getpid(), signal.SIGTERM)
                break
        except asyncio.CancelledError:
            break
        except Exception as e:
            logger.error(f"Error in idle timeout checker: {e}")

@asynccontextmanager
async def lifespan(app: FastAPI):
    try:
        await get_or_init_client(force_refresh=True)
    except Exception as e:
        logger.error(f"Startup init error: {e}")
    idle_task = None
    if os.environ.get("LISTEN_FDS"):
        idle_task = asyncio.create_task(check_idle_timeout())
    yield
    if idle_task:
        idle_task.cancel()
    global client
    if client:
        try:
            await client.close()
        except Exception:
            pass

app = FastAPI(lifespan=lifespan)

@app.middleware("http")
async def track_activity(request, call_next):
    global last_activity_time
    last_activity_time = time.time()
    return await call_next(request)

ERROR_PATTERNS = [
    "i seem to be encountering an error",
    "i encountered an error doing what you asked",
    "something went wrong",
    "i'm having trouble with that right now",
    "can i try something else for you"
]

def is_gemini_error_text(text: str) -> bool:
    low = text.lower().strip()
    return any(pattern in low for pattern in ERROR_PATTERNS)

@app.post("/chat")
async def chat(request: ChatRequest):
    async def generate():
        temp_file = None
        try:
            files = None
            if request.file_path and os.path.isfile(request.file_path):
                file_path = request.file_path
                if not os.path.splitext(file_path)[1]:
                    with open(file_path, "rb") as f:
                        header = f.read(16)
                    if header[:8] == b'\x89PNG\r\n\x1a\n':
                        ext = ".png"
                    elif header[:3] == b'\xff\xd8\xff':
                        ext = ".jpg"
                    elif header[:6] in (b'GIF87a', b'GIF89a'):
                        ext = ".gif"
                    elif header[:4] == b'RIFF' and header[8:12] == b'WEBP':
                        ext = ".webp"
                    else:
                        ext = ".png"
                    fd, temp_path = tempfile.mkstemp(suffix=ext)
                    os.close(fd)
                    shutil.copy2(file_path, temp_path)
                    file_path = temp_path
                    temp_file = temp_path
                files = [file_path]
                logger.info(f"Attaching file: {file_path}")
            elif request.file_path:
                logger.warning(f"file_path specified but not found: {request.file_path}")

            has_files = bool(files)
            max_attempts = 3
            failed_candidate_ids = set()

            for attempt in range(max_attempts):
                active_client = await get_or_init_client(
                    force_refresh=(attempt > 0),
                    require_authenticated=has_files,
                    exclude_ids=failed_candidate_ids if attempt > 0 else None
                )

                if not active_client or (has_files and getattr(active_client, "account_status", None) != AccountStatus.AVAILABLE):
                    if active_candidate_id:
                        failed_candidate_ids.add(active_candidate_id)
                    if attempt < max_attempts - 1:
                        logger.info(f"Attempt {attempt + 1}: Client not available. Switching to another profile...")
                        await asyncio.sleep(0.5)
                        continue

                    err_msg = "Image upload requires an active authenticated Gemini session. Please open Google Chrome and visit gemini.google.com to log in or refresh your session."
                    logger.warning(err_msg)
                    yield f"data: {json.dumps({'error': err_msg})}\n\n"
                    return

                collected_chunks = []
                failed = False
                first_chunk_error = False

                try:
                    target_model = None if request.model in (None, "", "unspecified") else request.model
                    async for chunk in active_client.generate_content_stream(request.prompt, model=target_model, files=files):
                        if hasattr(chunk, 'text_delta') and chunk.text_delta:
                            if not collected_chunks and is_gemini_error_text(chunk.text_delta):
                                first_chunk_error = True
                                break
                            
                            collected_chunks.append(chunk.text_delta)
                            yield f"data: {json.dumps({'text': chunk.text_delta})}\n\n"
                    
                    if first_chunk_error:
                        logger.warning(f"Attempt {attempt + 1}: Gemini returned conversational error text. Triggering silent session refresh...")
                        await asyncio.to_thread(silent_refresh_chrome_session)
                        failed = True
                    else:
                        # Completed successfully
                        break

                except Exception as stream_err:
                    logger.error(f"Attempt {attempt + 1} stream error: {stream_err}")
                    if has_files and attempt == 0:
                        logger.info("Stream error with file attached. Triggering silent session refresh...")
                        await asyncio.to_thread(silent_refresh_chrome_session)
                    failed = True

                if failed:
                    if active_candidate_id:
                        failed_candidate_ids.add(active_candidate_id)
                    if attempt < max_attempts - 1 and not collected_chunks:
                        logger.info("Retrying request with next available browser profile...")
                        await asyncio.sleep(0.5)
                        continue
                    else:
                        if not collected_chunks:
                            yield f"data: {json.dumps({'error': 'Failed to generate response after profile switch.'})}\n\n"
                        break

        except Exception as e:
            logger.error(f"Setup/Request error: {e}")
            yield f"data: {json.dumps({'error': str(e)})}\n\n"
        finally:
            if temp_file and os.path.exists(temp_file):
                os.remove(temp_file)

    return StreamingResponse(generate(), media_type="text/event-stream")

@app.get("/models")
async def list_models():
    try:
        active_client = await get_or_init_client()
        if not active_client:
            return []
        models = active_client.list_models()
        if not models:
            return []
        return [
            {
                "id": m.model_id,
                "name": m.display_name,
                "description": m.description,
                "is_available": m.is_available
            }
            for m in models if m.is_available
        ]
    except Exception as e:
        logger.error(f"list_models error: {e}")
        return []

def free_port(port: int = 8765):
    """Ensure no stale instance is occupying the target port."""
    import subprocess
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            if s.connect_ex(("127.0.0.1", port)) != 0:
                return  # Port is already free
        
        logger.info(f"Port {port} is occupied. Terminating stale process...")
        subprocess.run(["fuser", "-k", f"{port}/tcp"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(0.5)
    except Exception as e:
        logger.warning(f"Port cleanup check encountered: {e}")

if __name__ == "__main__":
    listen_fds = os.environ.get("LISTEN_FDS")
    if listen_fds and int(listen_fds) > 0:
        logger.info("Starting via systemd socket activation on fd 3")
        import uvicorn
        uvicorn.run(app, fd=3)
    else:
        free_port(8765)
        import uvicorn
        uvicorn.run(app, host="127.0.0.1", port=8765)
