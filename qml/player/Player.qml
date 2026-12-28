pragma Singleton
import QtQuick 2.0
import QtMultimedia 5.0
import "../api"
import "../py"

// Global playback engine + queue.
Item {
    id: player

    property var queue: []
    property var originalQueue: []
    property int index: -1
    readonly property var current: (index >= 0 && index < queue.length) ? queue[index] : null
    property bool shuffle: false
    property int repeatMode: 0            // 0 = off, 1 = all, 2 = one
    property string lastError: ""
    property bool _scrobbled: false
    property bool isLocal: false          // current track plays from a downloaded file
    // Set by the app at startup (Downloads.localPath). Kept as a hook so Player and
    // Downloads don't import each other: Qt 5.6 deadlocks on that cycle.
    property var localPathFor: null

    readonly property bool playing: audio.playbackState === Audio.PlayingState || waiting
    readonly property bool buffering: waiting || audio.status === Audio.Loading || audio.status === Audio.Buffering
                                      || audio.status === Audio.Stalled
    readonly property int position: waiting ? _resumeAt : audio.position
    readonly property int duration: audio.duration > 0 ? audio.duration
                                                       : (current ? current.duration * 1000 : 0)

    // Songs from a server are fetched whole (python/m8cache.py) and played as files; the
    // next one is fetched while this one plays. Only without PyOtherSide are they streamed.
    property bool active: false            // meant to be sounding, including while a song loads
    property bool waiting: false           // the current song is still being fetched
    property int loadPercent: 0
    property string _key: ""               // the current song in the cache
    property string _nextKey: ""
    property int _resumeAt: 0              // start here instead of at 0 (ms)
    property bool _retried: false          // this song already got its second try
    property int _failedSongs: 0           // songs in a row that didn't play

    Audio {
        id: audio
        autoPlay: false
        onStatusChanged: {
            if (status === Audio.EndOfMedia) endTimer.restart()
            else player._resume()
        }
        onSeekableChanged: player._resume()
        // Also when the system pauses us, for a call for example.
        onPlaybackStateChanged: if (playbackState === Audio.PausedState) player.active = false
        onError: {
            player._error = errorString || qsTr("Can't play this song")
            if (player.active && !player.waiting) failTimer.restart()
        }
        onPositionChanged: {
            if (position > 1000) player._failedSongs = 0
            if (player._scrobbled || !player.current) return
            var d = player.duration
            if (d > 0 && (position > d / 2 || position > 240000)) {
                player._scrobbled = true
                Api.scrobble(player.current.id, true)
            }
        }
    }

    // Not from inside the end signal: the engine is still stopping then, and would stop
    // the next song as well, leaving it selected but silent.
    Timer { id: endTimer; interval: 50; onTriggered: if (player.active && !player.waiting) player._ended() }

    property string _error: ""
    // Not from inside the error signal: the player can't be reloaded there.
    Timer { id: failTimer; interval: 50; onTriggered: if (player.active && !player.waiting) player._failed(player._error) }

    // Playback that stands still without saying why.
    Timer {
        interval: 1000; repeat: true
        running: player.active && !player.waiting
        property int seen: -1
        property int still: 0
        onRunningChanged: { seen = -1; still = 0 }
        onTriggered: {
            if (audio.position !== seen) { seen = audio.position; still = 0; return }
            if (++still < (player._key ? 5 : 20)) return
            still = 0
            player._failed(qsTr("Playback got stuck"))
        }
    }

    Connections {
        target: Py
        onEvent: {
            if (name === "songProgress") { if (args[0] === player._key) player.loadPercent = args[1] }
            else if (name === "songReady") player._songReady(args[0], args[1], args[2])
        }
    }

    function _songKey(song) { return Api.mode + "|" + Api.maxBitRate + "|" + song.id }
    function _songFile(song) {
        if (Api.mode === "local") return String(song.id)
        return localPathFor ? localPathFor(song.id) : ""
    }

    function _songReady(key, path, error) {
        if (key !== _key) return           // the next song: picked up when its turn comes
        if (path && active) _prefetch()
        if (!waiting) return
        waiting = false
        if (path) _start(Api.fileUrl(path))
        else { _retried = true; _failed(error) }       // the fetch has had its tries
    }

    function _start(url) {
        // Set to nothing first: the same address again would not be reloaded.
        audio.source = ""
        audio.source = url
        audio.play()
        _resume()
    }

    function _resume() {
        if (_resumeAt > 0 && !waiting && audio.seekable
                && (audio.status === Audio.Loaded || audio.status === Audio.Buffered)) {
            var ms = _resumeAt
            _resumeAt = 0
            audio.seek(ms)
        }
    }

    // Loads the current song, from a given spot.
    function _load(from) {
        endTimer.stop(); failTimer.stop()
        waiting = false
        audio.stop()
        _resumeAt = from
        loadPercent = 0
        _key = ""
        active = true
        var song = queue[index]
        var file = _songFile(song)
        isLocal = file.length > 0
        if (isLocal) { _start(Api.fileUrl(file)); _prefetch(); return }
        if (Py.failed) { _start(Api.streamUrl(song.id)); return }
        audio.source = ""
        var key = _songKey(song)
        _key = key
        waiting = true
        Py.call("song_fetch", [key, Api.streamUrl(song.id), _nextKey ? [_nextKey] : []], function (path) {
            if (path) player._songReady(key, path, "")
        }, function (e) { player._songReady(key, "", e) })
    }

    // Has the next song fetched. Called when the current one is complete.
    function _prefetch() {
        var i = index + 1
        if (i >= queue.length) { if (repeatMode !== 1) return; i = 0 }
        if (Api.mode === "local" || Py.failed || i === index) return
        if (_songFile(queue[i]).length > 0) return
        _nextKey = _songKey(queue[i])
        Py.call("song_fetch", [_nextKey, Api.streamUrl(queue[i].id), _key ? [_key] : []])
    }
    // The queue was changed while playing: something else may be next.
    function _requeued() { if (active && !waiting && index >= 0) _prefetch() }

    function _failed(msg) {
        if (!_retried) {
            var at = audio.position
            _retried = true
            _load(at)
            return
        }
        _failedSongs++
        // Everything failing means no connection: stop instead of racing through the queue.
        if (_failedSongs < 3 && index < queue.length - 1) { playIndex(index + 1); return }
        stop()
        lastError = msg
    }

    function _shuffled(a) {
        a = a.slice()
        for (var i = a.length - 1; i > 0; i--) {
            var j = Math.floor(Math.random() * (i + 1))
            var t = a[i]; a[i] = a[j]; a[j] = t
        }
        return a
    }

    // Replace the queue and start playing.
    function playList(songs, startIndex, shuffled) {
        if (!songs || songs.length === 0) return
        var q = songs.slice()
        originalQueue = q.slice()
        var start = startIndex || 0
        if (shuffled) {
            q = _shuffled(q)
            start = 0
            shuffle = true
        } else {
            shuffle = false
        }
        queue = q
        playIndex(start)
    }

    function enqueue(songs) {
        if (!songs || songs.length === 0) return
        if (queue.length === 0) { playList(songs, 0, false); return }
        queue = queue.concat(songs)
        _requeued()
        originalQueue = originalQueue.concat(songs)
    }

    function playNext(songs) {
        if (!songs || songs.length === 0) return
        if (queue.length === 0) { playList(songs, 0, false); return }
        var q = queue.slice()
        Array.prototype.splice.apply(q, [index + 1, 0].concat(songs))
        queue = q
        _requeued()
        originalQueue = originalQueue.concat(songs)
    }

    function playIndex(i) {
        if (i < 0 || i >= queue.length) return
        lastError = ""
        index = i
        _scrobbled = false
        _retried = false
        _load(0)
        Api.scrobble(queue[i].id, false)
    }

    function toggle() {
        if (!current) return
        if (playing) pause()
        else {
            if (audio.status === Audio.EndOfMedia || lastError !== "") playIndex(index)
            else if (audio.source == "") _load(_resumeAt)
            else { active = true; audio.play() }
        }
    }
    function play()  { if (current && !playing) toggle() }
    function pause() { 
        if (!playing) return
        active = false
        if (waiting) waiting = false      // keeps loading; play picks it up
        else audio.pause()
    }
    function stop()  { active = false; waiting = false; endTimer.stop(); failTimer.stop(); audio.stop() }

    function next() {
        if (index < queue.length - 1) playIndex(index + 1)
        else if (repeatMode === 1 && queue.length > 0) playIndex(0)
    }

    function previous() {
        if (audio.position > 4000 || index <= 0) seek(0)
        else playIndex(index - 1)
    }

    function seek(ms) {
        if (!current) return
        var d = duration
        ms = Math.max(0, d > 0 ? Math.min(ms, d - 1000) : ms)
        if (waiting) _resumeAt = ms
        else audio.seek(ms)
    }
    function seekBy(ms) { seek(position + ms) }

    function _ended() {
        if (repeatMode === 2) { playIndex(index); return }
        if (index < queue.length - 1) playIndex(index + 1)
        else if (repeatMode === 1 && queue.length > 0) playIndex(0)
        else active = false
    }

    function toggleShuffle() {
        if (queue.length === 0) { shuffle = !shuffle; return }
        var cur = current
        if (!shuffle) {
            originalQueue = queue.slice()
            var rest = queue.slice(0, index).concat(queue.slice(index + 1))
            queue = [cur].concat(_shuffled(rest))
            index = 0
            shuffle = true
        } else {
            var q = originalQueue.length ? originalQueue.slice() : queue.slice()
            var idx = 0
            for (var i = 0; i < q.length; i++) if (q[i] === cur) { idx = i; break }
            queue = q
            index = idx
            shuffle = false
        }
        _requeued()
    }

    function cycleRepeat() { repeatMode = (repeatMode + 1) % 3; _requeued() }

    function removeAt(i) {
        if (i < 0 || i >= queue.length) return
        var q = queue.slice()
        q.splice(i, 1)
        if (i < index) { queue = q; index = index - 1 }
        else if (i === index) {
            queue = q
            if (q.length === 0) { stop(); index = -1 }
            else playIndex(Math.min(i, q.length - 1))
        } else { queue = q; _requeued() }
    }

    function clear() {
        stop()
        _key = ""
        _nextKey = ""
        if (Py.ready) Py.call("song_drop_all", [])
        audio.source = ""
        queue = []
        originalQueue = []
        index = -1
    }
}
