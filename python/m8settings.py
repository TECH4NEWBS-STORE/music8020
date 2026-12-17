# App settings (source, server logins, quality...) as a JSON file in the app's
# Sailjail-whitelisted data folder. QML LocalStorage lands outside that folder
# when the app is sandboxed, so it was wiped on every close.

import json
import os

DATA_DIR = os.path.expanduser("~/.local/share/org.music8020/harbour-music8020")
SETTINGS_FILE = os.path.join(DATA_DIR, "settings.json")


def load_settings():
    try:
        with open(SETTINGS_FILE, "r", encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def save_settings(values):
    os.makedirs(DATA_DIR, exist_ok=True)
    tmp = SETTINGS_FILE + ".tmp"
    # Holds the Subsonic password: readable by the owner only.
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(dict(values), f)
    os.replace(tmp, SETTINGS_FILE)
    return True
