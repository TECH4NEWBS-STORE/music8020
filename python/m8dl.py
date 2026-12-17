# Music8020 downloader: runs inside the app through PyOtherSide.
# Saves tracks as <root>/<Album Artist>/<Album>/<NN - Title>.<ext> plus cover.jpg,
# keeps an index (song id -> file) so the player can play offline,
# and writes .m3u8 files for downloaded playlists.

import getpass
import json
import os
import queue
import re
import shutil
import threading
import urllib.request

try:
    import pyotherside
except ImportError:  # allows testing outside the app
    class _Stub:
        @staticmethod
        def send(*args):
            print("send", *args)
    pyotherside = _Stub()

DATA_DIR = os.path.expanduser("~/.local/share/org.music8020/harbour-music8020")
INDEX_FILE = os.path.join(DATA_DIR, "downloads.json")

_lock = threading.Lock()
_index = {}
_jobs = queue.Queue()
_cancelled = set()
_worker = None
_loaded = False


# ---------- index ----------
def _load():
    global _index, _loaded
    if _loaded:
        return
    try:
        with open(INDEX_FILE, "r", encoding="utf-8") as f:
            _index = json.load(f)
    except (OSError, ValueError):
        _index = {}
    _loaded = True


def _save():
    os.makedirs(DATA_DIR, exist_ok=True)
    tmp = INDEX_FILE + ".tmp"
    with _lock:
        data = json.dumps(_index)
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(data)
    os.replace(tmp, INDEX_FILE)


def get_index():
    """Entries whose files are present right now (an SD card may be out)."""
    _load()
    out = []
    with _lock:
        items = list(_index.values())
    for e in items:
        if os.path.exists(e.get("path", "")):
            cover = os.path.join(os.path.dirname(e["path"]), "cover.jpg")
            e = dict(e)
            e["cover"] = cover if os.path.exists(cover) else ""
            out.append(e)
    return out


# ---------- locations ----------
def locations():
    locs = [{"id": "device", "label": "Phone storage",
             "path": os.path.expanduser("~/Music/Music8020")}]
    try:
        user = getpass.getuser()
    except Exception:
        user = "defaultuser"
    seen = set()
    for base in ("/run/media/" + user, "/media/sdcard"):
        try:
            names = sorted(os.listdir(base))
        except OSError:
            continue
        for name in names:
            p = os.path.realpath(os.path.join(base, name))
            if p in seen or not os.path.isdir(p):
                continue
            seen.add(p)
            locs.append({"id": "sd:" + name, "label": "SD card (%s)" % name,
                         "path": os.path.join(p, "Music", "Music8020")})
    return locs


def resolve_location(loc_id):
    for l in locations():
        if l["id"] == loc_id:
            return l["path"]
    return None


# ---------- helpers ----------
_bad = re.compile(r'[\\/:*?"<>|#\x00-\x1f]')


def safe(name, fallback="Unknown"):
    name = _bad.sub("_", str(name or "")).strip().strip(".")
    name = re.sub(r"\s+", " ", name)
    return (name[:80].rstrip() or fallback)


def _fetch(url, path):
    tmp = path + ".part"
    req = urllib.request.Request(url, headers={"User-Agent": "Music8020"})
    with urllib.request.urlopen(req, timeout=60) as r:
        ctype = (r.headers.get("Content-Type") or "").lower()
        if "json" in ctype or "xml" in ctype or "text/" in ctype:
            body = r.read(4000).decode("utf-8", "replace")
            m = re.search(r'"message"\s*:\s*"([^"]+)"', body) or re.search(r'message="([^"]+)"', body)
            raise IOError(m.group(1) if m else "server refused the download")
        with open(tmp, "wb") as f:
            shutil.copyfileobj(r, f, 256 * 1024)
    if os.path.getsize(tmp) == 0:
        os.remove(tmp)
        raise IOError("empty file")
    os.replace(tmp, path)


# ---------- jobs ----------
def enqueue(job):
    """job = {id, kind: album|playlist, name, location, tracks: [...]}
    Each track: id, url, title, artist, albumArtist, album, albumId, track, disc,
    suffix, duration, coverArt, coverUrl."""
    global _worker
    _load()
    root = resolve_location(job.get("location", "device"))
    if not root:
        return {"ok": False, "error": "Storage location not found (SD card removed?)"}
    job["root"] = root
    _jobs.put(job)
    if _worker is None or not _worker.is_alive():
        _worker = threading.Thread(target=_run, daemon=True)
        _worker.start()
    return {"ok": True, "root": root}


def cancel(job_id):
    _cancelled.add(job_id)


def _run():
    while True:
        job = _jobs.get()
        try:
            _do(job)
        except Exception as e:  # never let the worker die
            pyotherside.send("jobDone", job.get("id"), 0, len(job.get("tracks", [])),
                             len(job.get("tracks", [])), str(e))


def _do(job):
    jid, root = job["id"], job["root"]
    tracks = job.get("tracks", [])
    total, done, failed = len(tracks), 0, 0
    last_error = ""
    paths = []
    pyotherside.send("progress", jid, 0, total, "")
    for t in tracks:
        if jid in _cancelled:
            break
        artist = safe(t.get("albumArtist") or t.get("artist"), "Unknown Artist")
        album = safe(t.get("album"), "Unknown Album")
        folder = os.path.join(root, artist, album)
        num = int(t.get("track") or 0)
        disc = int(t.get("disc") or 1)
        prefix = ("%d-" % disc if disc > 1 else "") + ("%02d - " % num if num else "")
        ext = safe(t.get("suffix") or "mp3", "mp3").lower()
        path = os.path.join(folder, prefix + safe(t.get("title"), "Track") + "." + ext)
        pyotherside.send("progress", jid, done + failed, total, t.get("title", ""))
        try:
            os.makedirs(folder, exist_ok=True)
            if not (os.path.exists(path) and os.path.getsize(path) > 0):
                _fetch(t["url"], path)
            cover = os.path.join(folder, "cover.jpg")
            if t.get("coverUrl") and not os.path.exists(cover):
                try:
                    _fetch(t["coverUrl"], cover)
                except Exception:
                    pass
            entry = {k: t.get(k) for k in ("id", "title", "artist", "artistId", "albumArtist", "album",
                                           "albumId", "track", "disc", "duration", "coverArt", "suffix",
                                           "source")}
            entry["path"] = path
            with _lock:
                _index[str(t["id"])] = entry
            paths.append(path)
            done += 1
        except Exception as e:
            failed += 1
            last_error = str(e)
            # don't leave empty album/artist folders behind after a failure
            for d in (folder, os.path.dirname(folder)):
                try:
                    if os.path.isdir(d) and not os.listdir(d) and d != root:
                        os.rmdir(d)
                except OSError:
                    pass
            pyotherside.send("trackError", jid, t.get("title", ""), str(e))
        if (done + failed) % 5 == 0:
            _save()
    _save()
    if job.get("kind") == "playlist" and paths:
        try:
            pl_dir = os.path.join(root, "Playlists")
            os.makedirs(pl_dir, exist_ok=True)
            with open(os.path.join(pl_dir, safe(job.get("name"), "Playlist") + ".m3u8"), "w",
                      encoding="utf-8") as f:
                f.write("#EXTM3U\n")
                for p in paths:
                    f.write(os.path.relpath(p, pl_dir) + "\n")
        except OSError:
            pass
    _cancelled.discard(jid)
    pyotherside.send("jobDone", jid, done, failed, total, last_error)


# ---------- removal ----------
def remove_songs(ids):
    _load()
    removed = 0
    dirs = set()
    for sid in ids:
        with _lock:
            e = _index.pop(str(sid), None)
        if not e:
            continue
        p = e.get("path", "")
        try:
            if os.path.exists(p):
                os.remove(p)
            removed += 1
            dirs.add(os.path.dirname(p))
        except OSError:
            pass
    # tidy empty album / artist folders (cover.jpg alone counts as empty)
    for d in dirs:
        try:
            rest = [f for f in os.listdir(d) if f != "cover.jpg"]
            if not rest:
                shutil.rmtree(d, ignore_errors=True)
                parent = os.path.dirname(d)
                if not os.listdir(parent):
                    os.rmdir(parent)
        except OSError:
            pass
    _save()
    return removed
