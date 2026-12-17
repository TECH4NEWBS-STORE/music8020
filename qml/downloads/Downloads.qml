pragma Singleton
import QtQuick 2.0
import "../api"
import "../py"

// Download manager facade. The work happens in python/m8dl.py.
Item {
    id: dl

    readonly property bool available: Py.ready
    readonly property string problem: Py.problem
    property var local: ({})        // songId -> entry {path, cover, title, ...}
    property var locations: [{ id: "device", label: qsTr("Phone storage"), path: "~/Music/Music8020" }]
    property var jobs: []           // [{id, name, done, failed, total, current, finished, error}]
    property int revision: 0        // bumps when `local` or `jobs` change
    property int _seq: 0
    readonly property bool busy: _activeCount() > 0
    readonly property int count: _count(revision)

    signal message(string text)

    function _count(rev) { var n = 0; for (var k in local) n++; return n }

    Connections {
        target: Py
        onReadyChanged: if (Py.ready) { dl.refreshLocations(); dl.refreshIndex() }
        onEvent: {
            if (name === "progress") dl._progress(args[0], args[1], args[2], args[3])
            else if (name === "trackError") dl._trackError(args[0], args[1], args[2])
            else if (name === "jobDone") dl._jobDone(args[0], args[1], args[2], args[3], args[4])
        }
    }

    function _job(id) {
        for (var i = 0; i < jobs.length; i++) if (jobs[i].id === id) return jobs[i]
        return null
    }
    function _touchJobs() { jobs = jobs.slice(); revision++ }

    function _progress(id, done, total, title) {
        var j = _job(id); if (!j) return
        j.done = done; j.total = total; j.current = title
        _touchJobs()
    }
    function _trackError(id, title, msg) {
        var j = _job(id); if (!j) return
        j.failed = (j.failed || 0) + 1
        j.error = msg
        _touchJobs()
    }
    function _jobDone(id, done, failed, total, err) {
        var j = _job(id); if (!j) return
        j.done = done; j.failed = failed; j.total = total; j.finished = true; j.current = ""
        if (err) j.error = err
        _touchJobs()
        refreshIndex()
        message(failed > 0 ? qsTr("%1: %2 of %3 downloaded (%4)").arg(j.name).arg(done).arg(total).arg(j.error || "")
                           : qsTr("Downloaded %1").arg(j.name))
    }

    function _activeCount() {
        var n = 0
        for (var i = 0; i < jobs.length; i++) if (!jobs[i].finished) n++
        return n
    }

    // ----- queries -----
    function refreshIndex() {
        Py.call("get_index", [], function (entries) {
            var m = {}
            for (var i = 0; i < entries.length; i++) m[String(entries[i].id)] = entries[i]
            dl.local = m
            dl.revision++
        })
    }
    function refreshLocations() {
        Py.call("locations", [], function (locs) { dl.locations = locs })
    }

    function localPath(id) { var e = local[String(id)]; return e ? e.path : "" }

    function countDownloaded(songs) {
        var n = 0
        for (var i = 0; i < songs.length; i++) if (local[String(songs[i].id)]) n++
        return n
    }

    function locationLabel(id) {
        for (var i = 0; i < locations.length; i++) if (locations[i].id === id) return locations[i].label
        return id === "device" ? qsTr("Phone storage") : qsTr("Missing: %1").arg(id)
    }
    function locationPath(id) {
        for (var i = 0; i < locations.length; i++) if (locations[i].id === id) return locations[i].path
        return ""
    }

    // Downloaded songs grouped into albums, sorted by artist then album.
    function albums() {
        var groups = {}, out = []
        for (var k in local) {
            var e = local[k]
            var key = e.albumId || ((e.albumArtist || e.artist) + "|" + e.album)
            if (!groups[key]) {
                groups[key] = { key: key, album: e.album || qsTr("Unknown album"),
                                artist: e.albumArtist || e.artist || "", cover: e.cover || "", songs: [] }
                out.push(groups[key])
            }
            groups[key].songs.push(e)
        }
        out.sort(function (a, b) {
            var x = (a.artist + " " + a.album).toLowerCase(), y = (b.artist + " " + b.album).toLowerCase()
            return x < y ? -1 : (x > y ? 1 : 0)
        })
        for (var i = 0; i < out.length; i++)
            out[i].songs.sort(function (a, b) { return ((a.disc || 1) - (b.disc || 1)) || ((a.track || 0) - (b.track || 0)) })
        return out
    }

    // Song object (as the Player uses) for a downloaded entry.
    function songFromLocal(e) {
        return { id: String(e.id), title: e.title || "", artist: e.artist || "", artistId: e.artistId || "",
                 album: e.album || "", albumId: e.albumId || "", albumArtist: e.albumArtist || "",
                 coverArt: e.cover ? "file://" + e.cover : "", duration: e.duration || 0,
                 track: e.track || 0, disc: e.disc || 1, suffix: e.suffix || "" }
    }

    // ----- actions -----
    function _track(s, keepSuffix) {
        return {
            id: s.id, url: Api.downloadUrl(s.id), title: s.title, artist: s.artist, artistId: s.artistId || "",
            albumArtist: s.albumArtist || "", album: s.album, albumId: s.albumId,
            track: s.track, disc: s.disc || 1, duration: s.duration, coverArt: s.coverArt, source: Api.mode,
            suffix: keepSuffix || (Api.downloadBitRate > 0 ? "mp3" : (s.suffix || "mp3")),
            coverUrl: s.coverArt ? Api.coverUrl(s.coverArt, 600) : ""
        }
    }

    // kind: album | playlist | artist | song. Songs already saved are skipped
    // (playlists still list them so the .m3u8 is complete).
    function download(kind, name, songs) {
        if (!Api.canDownload) { message(qsTr("These songs are already on the phone")); return }
        if (!Py.ready) { message(problem || qsTr("Downloads are starting up, try again")); return }
        var tracks = []
        for (var i = 0; i < songs.length; i++) {
            var e = local[String(songs[i].id)]
            if (e && kind !== "playlist") continue
            tracks.push(_track(songs[i], e ? e.suffix : ""))
        }
        if (tracks.length === 0) { message(qsTr("Already downloaded")); return }
        var job = { id: "job" + (++_seq), kind: kind, name: name, location: Api.downloadLocation, tracks: tracks }
        Py.call("enqueue", [job], function (res) {
            if (!res.ok) { dl.message(res.error); return }
            dl.jobs = dl.jobs.concat([{ id: job.id, name: name, done: 0, failed: 0, total: tracks.length,
                                        current: "", finished: false, error: "" }])
            dl.revision++
            dl.message(qsTr("Downloading %1 to %2").arg(name).arg(dl.locationLabel(Api.downloadLocation)))
        }, function (err) { dl.message(err) })
    }

    function cancelAll() {
        for (var i = 0; i < jobs.length; i++) if (!jobs[i].finished) Py.call("cancel", [jobs[i].id])
    }

    function clearFinished() {
        var keep = []
        for (var i = 0; i < jobs.length; i++) if (!jobs[i].finished) keep.push(jobs[i])
        jobs = keep; revision++
    }

    function remove(songs, cb) {
        var ids = []
        for (var i = 0; i < songs.length; i++) ids.push(String(songs[i].id))
        Py.call("remove_songs", [ids], function (n) {
            dl.refreshIndex()
            dl.message(n === 1 ? qsTr("Removed 1 downloaded song") : qsTr("Removed %1 downloaded songs").arg(n))
            if (cb) cb(n)
        })
    }
}
