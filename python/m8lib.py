# Music8020 local library: scans music folders (phone or SD card), keeps a cache of tags,
# and answers the same questions the Subsonic / Jellyfin backends do, with the same shapes:
#   artist   {id, name, albumCount, coverArt}
#   album    {id, name, artist, artistId, year, songCount, duration, coverArt}
#   song     {id, title, artist, artistId, album, albumId, albumArtist, coverArt, duration, track, disc, suffix}
#   playlist {id, name, songCount, duration, coverArt}
# Song ids are file paths, so the player can play them directly.

import hashlib
import json
import os
import random
import re
import threading
import time

import m8tags

try:
    import pyotherside
except ImportError:
    class _Stub:
        @staticmethod
        def send(*args):
            print("send", *args)
    pyotherside = _Stub()

DATA_DIR = os.path.expanduser("~/.local/share/org.music8020/harbour-music8020")
CACHE_FILE = os.path.join(DATA_DIR, "library.json")
COVER_DIR = os.path.join(DATA_DIR, "covers")
COVER_NAMES = ("cover", "folder", "front", "album", "albumart", "albumartsmall")
IMG_EXTS = (".jpg", ".jpeg", ".png")
PL_EXTS = (".m3u", ".m3u8")

_lock = threading.Lock()
_songs = {}        # path -> cached record
_playlists = []    # [path]
_folders = []
_built = None      # derived views, rebuilt after each scan
_scan_thread = None
_loaded = False


def _key(*parts):
    h = hashlib.md5("\x00".join(p.lower().strip() for p in parts).encode("utf-8", "replace"))
    return h.hexdigest()[:16]


def _furl(p):
    return "file://" + p if p else ""


# ---------------------------------------------------------------- cache
def _load():
    global _songs, _playlists, _folders, _loaded
    if _loaded:
        return
    try:
        with open(CACHE_FILE, "r", encoding="utf-8") as f:
            d = json.load(f)
        _songs = d.get("songs", {})
        _playlists = d.get("playlists", [])
        _folders = d.get("folders", [])
    except (OSError, ValueError):
        _songs, _playlists, _folders = {}, [], []
    _loaded = True


def _save():
    os.makedirs(DATA_DIR, exist_ok=True)
    with _lock:
        data = json.dumps({"songs": _songs, "playlists": _playlists, "folders": _folders})
    tmp = CACHE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(data)
    os.replace(tmp, CACHE_FILE)


# ---------------------------------------------------------------- folder browsing
def _user():
    try:
        import getpass
        return getpass.getuser()
    except Exception:
        return "defaultuser"


def roots():
    """Places the folder picker starts from."""
    out = []
    home = os.path.expanduser("~")
    for name, label in (("Music", "Phone · Music"), ("Downloads", "Phone · Downloads"),
                        ("Documents", "Phone · Documents")):
        p = os.path.join(home, name)
        if os.path.isdir(p):
            out.append({"path": p, "label": label})
    seen = set()
    for base in ("/run/media/" + _user(), "/media/sdcard"):
        try:
            names = sorted(os.listdir(base))
        except OSError:
            continue
        for n in names:
            p = os.path.join(base, n)
            rp = os.path.realpath(p)
            if rp in seen or not os.path.isdir(p):
                continue
            seen.add(rp)
            out.append({"path": p, "label": "SD card (%s)" % n})
    return out


def list_dirs(path):
    """Sub-folders of `path` plus how many audio files sit directly in it."""
    try:
        names = sorted(os.listdir(path), key=lambda s: s.lower())
    except OSError as e:
        return {"ok": False, "error": e.strerror or str(e), "dirs": [], "audio": 0}
    dirs, audio = [], 0
    for n in names:
        if n.startswith("."):
            continue
        p = os.path.join(path, n)
        if os.path.isdir(p):
            dirs.append({"path": p, "name": n})
        elif n.lower().endswith(m8tags.AUDIO_EXTS):
            audio += 1
    return {"ok": True, "dirs": dirs, "audio": audio}


def location_label(path):
    for r in roots():
        if path == r["path"] or path.startswith(r["path"] + "/"):
            rest = path[len(r["path"]):]
            return r["label"] + rest
    return path


# ---------------------------------------------------------------- scanning
def _guess(path, root, t):
    """Fill gaps from the file / folder names: <root>/Artist/Album/NN - Title.ext"""
    base = os.path.splitext(os.path.basename(path))[0]
    m = re.match(r"^\s*(?:(\d)-)?(\d{1,3})(?:\s*[-._)]\s*|\s+)(.+)$", base)
    if not t["title"]:
        t["title"] = m.group(3).strip() if m else base
    if not t["track"] and m:
        t["track"] = int(m.group(2))
    rel = os.path.relpath(os.path.dirname(path), root)
    parts = [] if rel == "." else rel.split(os.sep)
    if not t["album"] and parts:
        t["album"] = parts[-1]
    if not t["artist"]:
        t["artist"] = t["albumartist"] or (parts[-2] if len(parts) >= 2 else "")
    return t


def scan(folders):
    """Start a background (re)scan. Unchanged files are not re-read."""
    global _scan_thread, _folders
    _load()
    _folders = [f for f in folders if f]
    if _scan_thread is not None and _scan_thread.is_alive():
        return {"ok": True, "running": True}
    _scan_thread = threading.Thread(target=_scan, args=(list(_folders),), daemon=True)
    _scan_thread.start()
    return {"ok": True}


def scanning():
    return _scan_thread is not None and _scan_thread.is_alive()


def _scan(folders):
    global _songs, _playlists, _built
    err = ""
    try:
        found, pls, n = {}, [], 0
        missing = []
        for root in folders:
            if not os.path.isdir(root):
                missing.append(root)
                continue
            for dirpath, dirnames, filenames in os.walk(root):
                dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
                for fn in filenames:
                    low = fn.lower()
                    p = os.path.join(dirpath, fn)
                    if low.endswith(PL_EXTS):
                        pls.append(p)
                        continue
                    if not low.endswith(m8tags.AUDIO_EXTS) or fn.startswith("."):
                        continue
                    try:
                        st = os.stat(p)
                    except OSError:
                        continue
                    old = _songs.get(p)
                    if old and old.get("mtime") == int(st.st_mtime) and old.get("size") == st.st_size:
                        found[p] = old
                    else:
                        t, dur, _ = m8tags.read(p)
                        t = _guess(p, root, t)
                        t.update({"duration": dur, "mtime": int(st.st_mtime), "size": st.st_size,
                                  "suffix": os.path.splitext(fn)[1][1:].lower()})
                        found[p] = t
                    n += 1
                    if n % 50 == 0:
                        pyotherside.send("scanProgress", n)
        # Keep songs from folders that are only unplugged (SD card out), not removed.
        for p, rec in _songs.items():
            if p not in found and any(p.startswith(m + "/") for m in missing):
                found[p] = rec
        with _lock:
            _songs = found
            _playlists = sorted(pls)
            _built = None
        _save()
        _views()
        if missing:
            err = "Not found: " + ", ".join(missing)
    except Exception as e:
        err = str(e)
    pyotherside.send("scanDone", len(_songs), err)


# ---------------------------------------------------------------- derived views
def _album_cover(key, paths):
    d = os.path.dirname(paths[0])
    try:
        names = os.listdir(d)
    except OSError:
        names = []
    imgs = [n for n in names if n.lower().endswith(IMG_EXTS)]
    for want in COVER_NAMES:
        for n in imgs:
            if os.path.splitext(n)[0].lower() == want:
                return os.path.join(d, n)
    cached = os.path.join(COVER_DIR, key + ".jpg")
    if os.path.exists(cached):
        return cached
    for p in paths[:3]:
        _, _, pic = m8tags.read(p, True)
        if pic:
            try:
                os.makedirs(COVER_DIR, exist_ok=True)
                with open(cached, "wb") as f:
                    f.write(pic)
                return cached
            except OSError:
                break
    if imgs:
        return os.path.join(d, sorted(imgs)[0])
    return ""


def _views():
    global _built
    _load()
    with _lock:
        if _built is not None:
            return _built
        items = list(_songs.items())
    albums, artists = {}, {}
    for p, s in items:
        aa = s.get("albumartist") or s.get("artist") or "Unknown Artist"
        if s.get("album"):
            ak = _key(aa, s["album"])
        else:
            ak = _key("dir", os.path.dirname(p))
        a = albums.get(ak)
        if a is None:
            a = albums[ak] = {"id": ak, "name": s.get("album") or "Unknown Album", "artist": aa,
                              "artistId": _key(aa), "year": 0, "songCount": 0, "duration": 0,
                              "coverArt": "", "_paths": [], "_mtime": 0}
        a["_paths"].append(p)
        a["songCount"] += 1
        a["duration"] += s.get("duration") or 0
        a["year"] = max(a["year"], s.get("year") or 0)
        a["_mtime"] = max(a["_mtime"], s.get("mtime") or 0)
    for a in albums.values():
        a["_paths"].sort(key=lambda p: (_songs[p].get("disc") or 1, _songs[p].get("track") or 0,
                                        os.path.basename(p).lower()))
        a["coverArt"] = _furl(_album_cover(a["id"], a["_paths"]))
        r = artists.get(a["artistId"])
        if r is None:
            r = artists[a["artistId"]] = {"id": a["artistId"], "name": a["artist"], "albumCount": 0,
                                          "coverArt": "", "_albums": []}
        r["albumCount"] += 1
        r["_albums"].append(a["id"])
        if not r["coverArt"]:
            r["coverArt"] = a["coverArt"]
    byname = sorted(albums.values(), key=lambda a: _sortkey(a["name"]))
    built = {"albums": albums, "artists": artists, "byname": byname,
             "song_album": {p: ak for ak, a in albums.items() for p in a["_paths"]}}
    with _lock:
        _built = built
    return built


def _sortkey(s):
    s = (s or "").lower().strip()
    if s.startswith("the "):
        s = s[4:]
    return re.sub(r"^[^a-z0-9]+", "", s) or s


def _pub(d):
    return {k: v for k, v in d.items() if not k.startswith("_")}


def _song(p, v):
    s = _songs.get(p)
    if s is None:
        return None
    ak = v["song_album"].get(p, "")
    a = v["albums"].get(ak, {})
    return {"id": p, "title": s.get("title") or os.path.basename(p), "artist": s.get("artist") or "",
            "artistId": a.get("artistId", ""), "album": s.get("album") or a.get("name", ""),
            "albumId": ak, "albumArtist": a.get("artist", ""), "coverArt": a.get("coverArt", ""),
            "duration": s.get("duration") or 0, "track": s.get("track") or 0,
            "disc": s.get("disc") or 1, "suffix": s.get("suffix") or ""}


# ---------------------------------------------------------------- queries
def info():
    _load()
    return {"songs": len(_songs), "folders": _folders, "scanning": scanning()}


def artists():
    v = _views()
    out = [_pub(a) for a in v["artists"].values()]
    out.sort(key=lambda a: _sortkey(a["name"]))
    return out


def artist_albums(artist_id):
    v = _views()
    r = v["artists"].get(artist_id)
    if not r:
        return []
    out = [_pub(v["albums"][k]) for k in r["_albums"]]
    out.sort(key=lambda a: (-(a["year"] or 0), _sortkey(a["name"])))
    return out


def albums(kind, offset, size):
    v = _views()
    if kind == "newest":
        lst = sorted(v["albums"].values(), key=lambda a: -a["_mtime"])
    elif kind == "random":
        lst = list(v["albums"].values())
        random.shuffle(lst)
        offset = 0
    elif kind == "alphabeticalByArtist":
        lst = sorted(v["albums"].values(), key=lambda a: (_sortkey(a["artist"]), -(a["year"] or 0)))
    else:
        lst = v["byname"]
    return [_pub(a) for a in lst[offset:offset + size]]


def album(album_id):
    v = _views()
    a = v["albums"].get(album_id)
    if not a:
        return None
    return {"album": _pub(a), "songs": [s for s in (_song(p, v) for p in a["_paths"]) if s]}


def playlists():
    _load()
    out = []
    for p in _playlists:
        songs = _pl_paths(p)
        out.append({"id": p, "name": os.path.splitext(os.path.basename(p))[0], "songCount": len(songs),
                    "duration": sum((_songs[s].get("duration") or 0) for s in songs), "coverArt": ""})
    out.sort(key=lambda x: x["name"].lower())
    return out


def _pl_paths(path):
    d = os.path.dirname(path)
    out = []
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip().lstrip("﻿")
                if not line or line.startswith("#"):
                    continue
                if line.startswith("file://"):
                    line = line[7:]
                line = line.replace("\\", "/")
                p = os.path.normpath(line if os.path.isabs(line) else os.path.join(d, line))
                if p in _songs:
                    out.append(p)
    except OSError:
        pass
    return out


def playlist(pid):
    v = _views()
    songs = [s for s in (_song(p, v) for p in _pl_paths(pid)) if s]
    return {"playlist": {"id": pid, "name": os.path.splitext(os.path.basename(pid))[0],
                         "songCount": len(songs), "duration": sum(s["duration"] for s in songs),
                         "coverArt": songs[0]["coverArt"] if songs else ""},
            "songs": songs}


def search(q):
    v = _views()
    q = (q or "").lower().strip()
    if not q:
        return {"artists": [], "albums": [], "songs": []}
    ar = [_pub(a) for a in v["artists"].values() if q in a["name"].lower()]
    ar.sort(key=lambda a: _sortkey(a["name"]))
    al = [_pub(a) for a in v["byname"] if q in a["name"].lower() or q in a["artist"].lower()]
    with _lock:
        items = list(_songs.items())
    hits = [p for p, s in items if q in (s.get("title") or "").lower() or q in (s.get("artist") or "").lower()]
    hits.sort(key=lambda p: _sortkey(_songs[p].get("title")))
    return {"artists": ar[:30], "albums": al[:60], "songs": [_song(p, v) for p in hits[:100]]}


def random_songs(n):
    v = _views()
    with _lock:
        paths = list(_songs.keys())
    random.shuffle(paths)
    return [_song(p, v) for p in paths[:n]]


def song(path):
    return _song(path, _views())
