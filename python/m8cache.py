# Songs from a server are fetched whole and then played as files. A live stream can
# end early, stall or go silent; a complete file can't. The next song is fetched while
# the current one plays, so the queue goes on even if the connection drops for a while.
# Python 3.5+ (no f-strings).

import hashlib
import os
import shutil
import threading
import time
import urllib.error
import urllib.request

try:
    import pyotherside
except ImportError:  # allows testing outside the app
    class _Stub:
        @staticmethod
        def send(*args):
            print("send", *args)
    pyotherside = _Stub()

CACHE_DIR = os.path.expanduser("~/.cache/org.music8020/harbour-music8020/songs")
TIMEOUT = 20                 # seconds without data before trying again
TRIES = 5
SPARE = 50 * 1024 * 1024     # disk space to leave free

_lock = threading.Lock()
_jobs = {}                   # key -> Job that is still running
_clean = False


class Refused(Exception):
    """The server answered, and trying again won't help."""


class Job:
    def __init__(self, key, url, path):
        self.key, self.url, self.path = key, url, path
        self.stop = threading.Event()
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self):
        # Every job writes its own file, so a dropped one can't spoil its successor.
        tmp = "%s.%d.part" % (self.path, id(self))
        error = ""
        for n in range(TRIES):
            if n and self.stop.wait(2 ** (n - 1)):
                break
            try:
                self._fetch(tmp)
                error = ""
                break
            except Refused as e:
                error = str(e)
                break
            except urllib.error.HTTPError as e:
                error = "Server returned HTTP %d" % e.code
                if 400 <= e.code < 500 and e.code not in (408, 429):
                    break
            except Exception as e:
                error = str(e) or e.__class__.__name__
        with _lock:
            dropped = self.stop.is_set()
            if not dropped:
                if not error:
                    try:
                        os.replace(tmp, self.path)
                    except OSError as e:
                        error = str(e)
                _jobs.pop(self.key, None)
        if dropped or error:
            try:
                os.remove(tmp)
            except OSError:
                pass
        if not dropped:
            pyotherside.send("songReady", self.key, "" if error else self.path, error)

    def _fetch(self, tmp):
        req = urllib.request.Request(self.url, headers={"User-Agent": "Music8020", "Accept-Encoding": "identity"})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
            ctype = (r.headers.get("Content-Type") or "").lower()
            if "json" in ctype or "xml" in ctype or "text/" in ctype:
                raise Refused("The server can't play this song")
            total = int(r.headers.get("Content-Length") or 0)
            if total + SPARE > shutil.disk_usage(os.path.dirname(tmp)).free:
                raise Refused("The phone's storage is full")
            pos, told = 0, 0
            with open(tmp, "wb") as f:
                while not self.stop.is_set():
                    d = r.read(64 * 1024)       # raises if a stream without a length is cut
                    if not d:
                        break
                    f.write(d)
                    pos += len(d)
                    if total and time.monotonic() - told > 0.5:
                        told = time.monotonic()
                        pyotherside.send("songProgress", self.key, 100 * pos // total)
            if not self.stop.is_set() and (pos == 0 or pos < total):
                raise IOError("The connection was cut")


def _path(key):
    return os.path.join(CACHE_DIR, hashlib.md5(key.encode("utf-8")).hexdigest())


def song_fetch(key, url, keep):
    """Path of the complete song, or "" and a songReady event later. Everything
    that is neither this song nor in keep is dropped."""
    global _clean
    path = _path(key)
    with _lock:
        os.makedirs(CACHE_DIR, exist_ok=True)
        wanted = set([key]) | set(keep or [])
        for k in list(_jobs):
            if k not in wanted:
                _jobs.pop(k).stop.set()
        files = set(os.path.basename(_path(k)) for k in wanted)
        for n in os.listdir(CACHE_DIR):
            # .part files belong to running jobs, except those left by an earlier run
            if n not in files and (not _clean or not n.endswith(".part")):
                try:
                    os.remove(os.path.join(CACHE_DIR, n))
                except OSError:
                    pass
        _clean = True
        if key in _jobs:
            return ""
        if os.path.exists(path):
            return path
        _jobs[key] = Job(key, url, path)
        return ""


def song_drop_all():
    """Another server or log-out: forget everything."""
    with _lock:
        for k in list(_jobs):
            _jobs.pop(k).stop.set()
        shutil.rmtree(CACHE_DIR, ignore_errors=True)
