#!/usr/bin/env python3
import json
import time
import sys
import argparse
import subprocess
from pathlib import Path
import os
import signal
import requests
from requests import HTTPError

# --- Configuration ---
HORIZON_DOMAIN = os.environ.get("HORIZON_DOMAIN", "##DOMAIN##")  # e.g., myenv.horizon-sdv.com

KEYCLOAK_URL = os.environ.get("KEYCLOAK_URL", f"https://{HORIZON_DOMAIN}/auth")
REALM = os.environ.get("REALM", "horizon")
CLIENT_ID = os.environ.get("CLIENT_ID", "mcp-gateway-registry-cli")

MCP_REGISTRY_URL = os.environ.get("MCP_REGISTRY_URL", f"https://mcp.{HORIZON_DOMAIN}")
GEMINI_CONFIG_DIR = Path.home() / ".gemini"
GEMINI_SETTINGS_FILE = GEMINI_CONFIG_DIR / "settings.json"
TOKEN_FILE = GEMINI_CONFIG_DIR / "mcp-gateway-registry-token.json"

MANAGED_BY = "mcp-gateway-registry"
MANAGED_META_KEY = "meta"
MANAGED_META_FIELD = "managedBy"

# Daemon state; Used as a single-instance state file for both daemon and foreground refresh loops
DAEMON_STATE_FILE = GEMINI_CONFIG_DIR / "mcp-gateway-refresh-state.json"

OIDC_URL = f"{KEYCLOAK_URL}/realms/{REALM}/protocol/openid-connect"
DEVICE_AUTH_URL = f"{OIDC_URL}/auth/device"
TOKEN_URL = f"{OIDC_URL}/token"

EXPIRY_SAFETY_SECONDS = 60 # Refresh tokens this many seconds before expiry


def ensure_config_dir():
    """Ensure Gemini config directory and settings file exist."""
    GEMINI_CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    if not GEMINI_SETTINGS_FILE.exists():
        with open(GEMINI_SETTINGS_FILE, 'w') as f:
            json.dump({}, f, indent=2)


def device_login():
    """Initiates Device Authorization Flow and polls for token."""
    print(f"[*] Initiating Device Auth with {CLIENT_ID}...")

    resp = requests.post(DEVICE_AUTH_URL, data={"client_id": CLIENT_ID}, timeout=30)
    resp.raise_for_status()
    device_data = resp.json()

    device_code = device_data["device_code"]
    verification_uri = device_data["verification_uri_complete"]
    interval = device_data.get("interval", 5)
    expires_in = device_data.get("expires_in", 300)

    print(f"\nPlease authenticate via browser:\n\n   {verification_uri}\n")
    print(f"Waiting for login... (Expires in {expires_in}s)")

    start_time = time.time()
    while time.time() - start_time < expires_in:
        time.sleep(interval)

        token_resp = requests.post(TOKEN_URL, data={
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
            "device_code": device_code,
            "client_id": CLIENT_ID
        }, timeout=30)

        if token_resp.status_code == 200:
            print("\n[+] Login Successful!")
            return token_resp.json()

        err = token_resp.json().get("error")
        if err == "authorization_pending":
            continue
        elif err == "slow_down":
            interval += 2
        else:
            raise RuntimeError(f"Device flow failed: {err}")

    raise RuntimeError("Device flow timed out.")


def refresh_access_token(refresh_token):
    resp = requests.post(TOKEN_URL, data={
        "grant_type": "refresh_token",
        "refresh_token": refresh_token,
        "client_id": CLIENT_ID
    }, timeout=30)
    resp.raise_for_status()
    return resp.json()


def fetch_mcp_servers(access_token):
    headers = {"Authorization": f"Bearer {access_token}"}
    resp = requests.get(f"{MCP_REGISTRY_URL}/api/servers", headers=headers, timeout=30)
    resp.raise_for_status()
    data = resp.json()
    return data.get("servers", [])


def save_token_file(token_data):
    token_data = dict(token_data)
    token_data["obtained_at"] = int(time.time())
    with open(TOKEN_FILE, 'w') as f:
        json.dump(token_data, f, indent=2)


def load_token_file():
    with open(TOKEN_FILE, 'r') as f:
        return json.load(f)


def is_access_token_fresh(token_data, *, safety_seconds=EXPIRY_SAFETY_SECONDS):
    """Checks if access token is still valid with safety margin."""
    access_token = token_data.get("access_token")
    expires_in = token_data.get("expires_in")
    obtained_at = token_data.get("obtained_at")

    if not access_token or not isinstance(expires_in, (int, float)) or not isinstance(obtained_at, (int, float)):
        return False

    expires_at = int(obtained_at) + int(expires_in)
    now = int(time.time())
    return now < (expires_at - int(safety_seconds))


def try_get_access_token_noninteractive():
    """Tries to get access token from existing token file, refreshing if needed."""
    if not TOKEN_FILE.exists():
        return None

    try:
        token_data = load_token_file()
    except Exception:
        return None

    if is_access_token_fresh(token_data):
        return token_data.get("access_token")

    refresh_token = token_data.get("refresh_token")
    if not refresh_token:
        return None

    try:
        new_tokens = refresh_access_token(refresh_token)
    except Exception:
        return None

    save_token_file(new_tokens)
    return new_tokens.get("access_token")


def get_access_token_interactive_fallback():
    """Gets access token, trying existing session first, else interactive login."""
    access = try_get_access_token_noninteractive()
    if access:
        print("[*] Using existing session (no browser login needed).")
        return access

    token_data = device_login()
    save_token_file(token_data)
    return token_data["access_token"]


def update_gemini_config(access_token, servers, *, prune=False, force=False):
    try:
        with open(GEMINI_SETTINGS_FILE, 'r') as f:
            config = json.load(f)
    except json.JSONDecodeError:
        config = {}

    if not isinstance(config, dict):
        config = {}

    # Clear existing mcpServers if force is set
    if force:
        config["mcpServers"] = {}

    # Initialize mcpServers if missing or invalid
    if "mcpServers" not in config or not isinstance(config["mcpServers"], dict):
        config["mcpServers"] = {}

    existing = config["mcpServers"]
    base = MCP_REGISTRY_URL.rstrip("/") # base URL without trailing slash

    desired_names = set()
    for server in servers:
        s_name = server.get("display_name")
        s_path = server.get("path")
        if not s_name or not s_path:
            continue

        desired_names.add(s_name) # track latest server names to prune unmanaged ones later
        s_path = "/" + s_path.strip("/")
        s_url = f"{base}{s_path}/mcp"

        existing[s_name] = {
            MANAGED_META_KEY: {MANAGED_META_FIELD: MANAGED_BY},
            "httpUrl": s_url,
            "headers": {"Authorization": f"Bearer {access_token}"}
        }
        print(f"[+] Upserted MCP server (managed): {s_name}")

    # Prune previously managed servers that are no longer in the desired list if prune is set
    if prune:
        to_delete = []
        for name, entry in existing.items():
            meta = entry.get(MANAGED_META_KEY) if isinstance(entry, dict) else None
            if isinstance(meta, dict) and meta.get(MANAGED_META_FIELD) == MANAGED_BY:
                if name not in desired_names:
                    to_delete.append(name)

        # Delete the marked servers
        for name in to_delete:
            del existing[name]
            print(f"[-] Pruned MCP server (managed, no longer in registry): {name}")

    with open(GEMINI_SETTINGS_FILE, 'w') as f:
        json.dump(config, f, indent=2)

    print(f"[*] Updated {GEMINI_SETTINGS_FILE}.")


def fetch_servers_with_auto_retry(access_token):
    """Fetch servers, retrying once on 401 Unauthorized after refreshing token."""
    try:
        return fetch_mcp_servers(access_token)
    except HTTPError as e:
        if e.response is not None and e.response.status_code == 401:
            new_access = try_get_access_token_noninteractive()
            if new_access and new_access != access_token:
                return fetch_mcp_servers(new_access)
        raise


# ---Cross platform (Win + Linux) Daemon helpers for managing both foreground and daemon (background) refresh loops---

_LOCK_HANDLE = None # Global lock handle for single-instance enforcement

def _lock_state_file():
    """
    Cross-platform best-effort lock to prevent races between terminals.
    Keeps the lock held for the lifetime of the refresh loop.
    """
    global _LOCK_HANDLE
    GEMINI_CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    _LOCK_HANDLE = open(DAEMON_STATE_FILE, "a+", encoding="utf-8")

    if sys.platform.startswith("win"):
        import msvcrt
        try:
            _LOCK_HANDLE.seek(0)
            msvcrt.locking(_LOCK_HANDLE.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            raise SystemExit("Another refresh loop is already starting/running (lock busy).")
    else:
        import fcntl
        try:
            fcntl.flock(_LOCK_HANDLE, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            raise SystemExit("Another refresh loop is already starting/running (lock busy).")
        

def _pid_is_running(pid: int) -> bool:
    if pid <= 0:
        return False

    if sys.platform.startswith("win"):
        # See if PID appears in tasklist output
        result = subprocess.run(
            ["tasklist", "/FI", f"PID eq {pid}"],
            capture_output=True,
            text=True
        )
        return str(pid) in (result.stdout or "")
    else:
        # POSIX existence check: signal 0 does not kill; it only checks.
        try:
            os.kill(pid, 0)
            return True
        except OSError:
            return False


def _read_daemon_state():
    if not DAEMON_STATE_FILE.exists():
        return None
    try:
        return json.loads(DAEMON_STATE_FILE.read_text(encoding="utf-8"))
    except Exception:
        return None


def _write_daemon_state(pid: int, mode: str):
    DAEMON_STATE_FILE.write_text(
        json.dumps(
            {
                "pid": pid,
                "mode": mode,  # 'daemon' or 'foreground'
                "script": str(Path(__file__).resolve()),
                "started_at": int(time.time()),
            },
            indent=2,
        ),
        encoding="utf-8",
    )


def _clear_daemon_state():
    try:
        DAEMON_STATE_FILE.unlink(missing_ok=True)
    except Exception:
        pass
    

def daemon_status():
    """Check if any refresh loop (daemon or foreground) is running."""
    state = _read_daemon_state()
    if not state:
        return False, None, None

    pid = int(state.get("pid", 0)) or None
    mode = state.get("mode")
    script = state.get("script")

    # Check if the recorded script matches this script
    if script != str(Path(__file__).resolve()):
        return False, pid, mode

    # Check if the recorded PID is running
    if pid and _pid_is_running(pid):
        return True, pid, mode

    # Script not running; clean up stale state
    _clear_daemon_state()
    return False, None, None


def daemon_stop():
    running, pid, mode = daemon_status()
    if not pid:
        print("[*] Refresh loop is not running.")
        return

    if not running:
        print(f"[*] Refresh loop is not running (stale PID {pid}). Cleaning state.")
        _clear_daemon_state()
        return

    print(f"[*] Stopping refresh loop (mode={mode}, PID {pid})...")
    try:
        if sys.platform.startswith("win"):
            subprocess.run(["taskkill", "/PID", str(pid), "/F"], check=False)
        else:
            os.kill(pid, signal.SIGTERM)
    finally:
        _clear_daemon_state()

    print("[*] Stop requested.")


def _start_detached_refresh_process():
    """Start the current script in --refresh-only mode as a detached background process."""
    python_exe = str(Path(sys.executable).resolve())
    script_path = str(Path(__file__).resolve())
    args = [python_exe, script_path, "--refresh-only"]

    if sys.platform.startswith("win"):
        creationflags = 0
        if hasattr(subprocess, "DETACHED_PROCESS"):
            creationflags |= subprocess.DETACHED_PROCESS  # detach from console
        if hasattr(subprocess, "CREATE_NEW_PROCESS_GROUP"):
            creationflags |= subprocess.CREATE_NEW_PROCESS_GROUP  # independent group

        p = subprocess.Popen(
            args,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            close_fds=True,
            creationflags=creationflags
        )
        return p.pid

    # POSIX detach: new session; parent can exit cleanly
    p = subprocess.Popen(
        args,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        close_fds=True,
        start_new_session=True
    )
    return p.pid


def ensure_no_parallel_refresh():
    running, pid, mode = daemon_status()
    if running:
        raise SystemExit(
            f"Refresh loop already running (mode={mode}, PID={pid}). "
            f"Stop it first. If its a daemon, use '--daemon-stop' option."
        )


def daemon_start():
    ensure_no_parallel_refresh()

    new_pid = _start_detached_refresh_process()
    print(f"[*] Started background refresh (PID {new_pid}).")


def token_refresh_loop(*, prune=False, force=False):
    """
    Foreground refresh loop.
    When started via --daemon-start, it runs detached in the background.
    """
    # Lock to prevent race between terminals
    _lock_state_file()

    # Prevent parallel runs (also auto-cleans stale state)
    ensure_no_parallel_refresh()

    # Write current PID and mode to state file
    mode = "foreground" if sys.stdin.isatty() else "daemon"  # detect if run in terminal (a tty)
    _write_daemon_state(os.getpid(), mode)

    # Load existing token file
    try:
        token_data = load_token_file()
    except Exception:
        raise SystemExit(f"Token file not found/invalid: {TOKEN_FILE}. Run --login first.")

    # Token refresh loop
    try:
        while True:
            refresh_token = token_data.get("refresh_token")
            if not refresh_token:
                raise SystemExit("No refresh_token available; login again.")

            expires_in = token_data.get("expires_in", 300)
            sleep_time = max(10, int(expires_in) - EXPIRY_SAFETY_SECONDS)
            time.sleep(sleep_time)

            try:
                new_tokens = refresh_access_token(refresh_token)
            except Exception:
                # SSO expired/revoked refresh token.
                raise SystemExit("Refresh failed (SSO likely expired). Please run the script again to login.")

            token_data = new_tokens
            save_token_file(token_data)

            servers = fetch_mcp_servers(token_data["access_token"])
            update_gemini_config(token_data["access_token"], servers, prune=prune, force=force)
    finally:
        # Clean daemon state on exit to avoid stale PID files.
        _clear_daemon_state()

        # Release lock handle
        global _LOCK_HANDLE
        try:
            if _LOCK_HANDLE:
                _LOCK_HANDLE.close()
        except Exception:
            pass # ignore errors on close
        _LOCK_HANDLE = None


def main():
    parser = argparse.ArgumentParser(
        description="Automatic MCP servers config setup for Gemini.Login to MCP Gateway Registry via Keycloak (Device Flow), fetch MCP servers, update Gemini settings, and optionally run a session-only background refresh daemon."
    )

    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--login",
        action="store_true",
        help="Interactive login if needed. Reuses existing token/refresh token first to avoid repeated browser login."
    )
    mode.add_argument(
        "--refresh-only",
        action="store_true",
        help="Run the refresh loop in the foreground (used internally by --daemon-start)."
    )

    parser.add_argument("--daemon-start", action="store_true", help="Start background refresh (detached process, session-only).")
    parser.add_argument("--daemon-status", action="store_true", help="Show background refresh status.")
    parser.add_argument("--daemon-stop", action="store_true", help="Stop background refresh.")

    parser.add_argument("--prune", action="store_true", help="Remove only servers previously managed by this tool that are no longer present in the registry for this user.")
    parser.add_argument("--force", action="store_true", help="Replace the entire mcpServers block with only registry servers (more destructive).")

    args = parser.parse_args()
    ensure_config_dir()

    if args.daemon_status:
        running, pid, mode = daemon_status()
        if running:
            print(f"[*] Refresh loop is running (mode={mode}, PID {pid}).")
        else:
            print("[*] Refresh loop is NOT running.")
        return

    if args.daemon_stop:
        daemon_stop()
        return

    if args.refresh_only:
        print("[*] Starting foreground token refresh loop...")
        token_refresh_loop(prune=args.prune, force=args.force)
        return

    # default behavior
    if not args.login:
        args.login = True

    access_token = get_access_token_interactive_fallback()
    servers = fetch_servers_with_auto_retry(access_token)
    if not servers:
        raise RuntimeError(f"No servers returned from {MCP_REGISTRY_URL}/api/servers.")

    if args.force:
        print("[!] --force is set: this will replace the entire mcpServers block in settings.json.")

    update_gemini_config(access_token, servers, prune=args.prune, force=args.force)

    if args.daemon_start:
        daemon_start()
        print("[*] Done.")
        return

    # Check if ALREADY running before asking
    is_running, pid, mode = daemon_status()

    if is_running:
        print(f"[*] Background token refresh is already active (PID {pid}, mode={mode}).")
    else:
        try:
            answer = input("Start background token refresh for this session now? (y/N): ").strip().lower()
            if answer in ("y", "yes"):
                daemon_start()
            elif answer in ("n", "no", ""):
                print("[*] Background refresh not started.")
        except KeyboardInterrupt:
            print("\n[*] Operation cancelled.")

    print("[*] Done.")


if __name__ == "__main__":
    main()
