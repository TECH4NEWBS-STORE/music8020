# Entry module loaded by the app through PyOtherSide: downloads (m8dl) and the
# local music library (m8lib) behind one import.

from m8cache import song_fetch, song_drop_all  # noqa: F401
from m8settings import (load_settings, save_settings)  # noqa: F401
from m8dl import (get_index, locations, enqueue, cancel, remove_songs)  # noqa: F401
from m8lib import (roots, list_dirs, location_label, scan, scanning, info, artists,  # noqa: F401
                   artist_albums, albums, album, playlists, playlist, search, random_songs, song)

import traceback as _tb

_FUNCS = {n: f for n, f in globals().items() if callable(f) and not n.startswith("_")}


def run(name, args):
    """Single entry point: never raises, so the QML side always gets an answer."""
    f = _FUNCS.get(name)
    if f is None:
        return {"ok": False, "error": "unknown call " + name}
    try:
        return {"ok": True, "result": f(*(args or []))}
    except Exception as e:
        _tb.print_exc()
        return {"ok": False, "error": str(e) or e.__class__.__name__}
