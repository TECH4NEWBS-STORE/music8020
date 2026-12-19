<p align="center"><img src="logo-preview.png" width="128" alt="Music8020 logo"></p>

<h1 align="center">Music8020</h1>

<p>
  <img src="screenshots/setup.png" width="200">
  <img src="screenshots/home.png" width="200">
  <img src="screenshots/album.png" width="200">
  <img src="screenshots/downloads.png" width="200">
</p>

Music player for Sailfish OS, tuned for the Commodore Callback 8020 (480x640 portrait screen,
D-pad and keypad). Formerly **Sub8020**. Three music sources, picked on first launch
(and switchable any time in Settings → Music source):

- **Music on this phone**: pick a folder on phone storage or the SD card. Works fully offline.
  Tags are read from MP3, FLAC, Ogg Vorbis, Opus and M4A; cover art from `cover.jpg` / `folder.jpg`
  or embedded pictures; `.m3u` / `.m3u8` files become playlists.
- **Subsonic server** (Navidrome, Airsonic, Gonic, ...): stream and download.
- **Jellyfin server**: stream and download (the app keeps a login token, not the password).

QML plus a small Python part (PyOtherSide) for the local library and downloads, so the RPM is `noarch`.

## Install on the phone
On the phone the app is called **Music**; the package is `harbour-music8020`.

1. Settings → Untrusted software → allow.
2. Download `harbour-music8020-0.3.5-1.noarch.rpm` from [Releases](https://github.com/TECH4NEWBS-STORE/music8020/releases), copy it to the phone and tap it, or:
   `devel-su pkcon install-local harbour-music8020-0.3.5-1.noarch.rpm`
   (It replaces Sub8020 / Flipsonic automatically. Settings and the download list start fresh.)
3. The local library and downloads need PyOtherSide. It's pulled in automatically when available; otherwise:
   `devel-su pkcon install pyotherside-qml-plugin-python3-qt5`

## Keys
Lists: Up/Down move · OK or Right open · Left/Back go back · 2–9 jump to letter · * / # page · 1 top · 0 Now Playing
**Options** for the selected row (download song / album / whole artist / playlist, play next, add to queue,
go to album or artist, delete from phone): the Options/Menu soft key, **hold OK**, or long-tap. "Options"
shows top right when a list has them.
Player: OK/5 play-pause · Left/Right prev/next (hold = seek) · Up back · Down queue · 1 shuffle · 3 repeat ·
4/6 ±15 s · 8 album · 9 artist · # key help
Queue: 7 removes the selected song.
If a key does nothing, use Settings → Key tester and note the code it shows.

## Downloads (Subsonic / Jellyfin)
- Album or playlist screen: the "Download" row.
- Artist screen: "Download all albums" (the whole catalogue in one go).
- One song: Options → Download song.
Files go to `Music/Music8020/<Album Artist>/<Album>/NN - Title.ext` (plus cover.jpg) on phone storage or an SD
card (Settings → Save downloads to). Playlists also get `Music/Music8020/Playlists/<name>.m3u8`.
A dot next to a song means it's saved; saved songs play from the file automatically (Home → Downloads).

## Layout
- `qml/api/Api.qml` – one library API over all three sources + settings
- `qml/py/` – the PyOtherSide bridge (singleton `Py`)
- `python/m8lib.py` (local library), `m8tags.py` (tag reader), `m8dl.py` (downloads), `music8020.py` (entry)

## Build
    podman build -t sub8020-build -f Containerfile .
    podman run --rm -v $PWD:/src:Z sub8020-build sh /src/build.sh     # → dist/*.rpm

## Test (Qt 5.6 like Sailfish, Silica stubs, real PyOtherSide)
The flow covers first run → local folder → Jellyfin → Subsonic (demo.navidrome.org). It expects sample music
in `~/music8020-testdata/music` and a Jellyfin server on localhost:8096 (user demo / demo) serving it:

    podman run -d --name m8-jellyfin -p 8096:8096 -v ~/music8020-testdata/jf-config:/config:Z \
      -v ~/music8020-testdata/jf-cache:/cache:Z -v ~/music8020-testdata/music:/music:Z,ro docker.io/jellyfin/jellyfin
    podman build -t sub8020-qt56 -f qt56/Containerfile qt56
    sh test/prep.sh
    podman run --rm --network host -v $PWD/test:/t:Z -v $PWD/test/out:/out:Z \
      -v ~/music8020-testdata/music:/root/Music/TestMusic:ro,z -e QML2_IMPORT_PATH=/t/stubs -w /t sub8020-qt56 \
      sh -c 'dbus-uuidgen > /etc/machine-id; xvfb-run -a -s "-screen 0 1024x768x24 +extension GLX +render" \
             /usr/lib64/qt5/bin/qmltestrunner -input run.qml'
Screenshots land in test/out/.

## Qt 5.6 rules (Sailfish's app Qt) — learned the hard way
- Don't use JS identifiers Qt 5.6 reserves (e.g. `var as`); always run qmllint in the qt56 container.
- Singletons must not import each other in a cycle (Qt 5.6 deadlocks): api/, player/, downloads/, py/ are separate
  folders and `Py` imports nothing.
- With `import QtQuick 2.0`, newer properties (e.g. `activeFocusOnTab`) are unavailable.
- Never declare a property called `status` on a Page (it hides Silica's page status).
- Python must stay 3.5-compatible for the test image (no f-strings).

## License
MIT, see [LICENSE](LICENSE).
