pragma Singleton
import QtQuick 2.0
import QtMultimedia 5.0
import "../api"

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

    readonly property bool playing: audio.playbackState === Audio.PlayingState
    readonly property bool buffering: audio.status === Audio.Loading || audio.status === Audio.Buffering
                                      || audio.status === Audio.Stalled
    readonly property int position: audio.position
    readonly property int duration: audio.duration > 0 ? audio.duration
                                                       : (current ? current.duration * 1000 : 0)

    Audio {
        id: audio
        autoPlay: false
        onStatusChanged: {
            if (status === Audio.EndOfMedia) player._ended()
        }
        onError: player.lastError = errorString
        onPositionChanged: {
            if (player._scrobbled || !player.current) return
            var d = player.duration
            if (d > 0 && (position > d / 2 || position > 240000)) {
                player._scrobbled = true
                Api.scrobble(player.current.id, true)
            }
        }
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
        originalQueue = originalQueue.concat(songs)
    }

    function playNext(songs) {
        if (!songs || songs.length === 0) return
        if (queue.length === 0) { playList(songs, 0, false); return }
        var q = queue.slice()
        Array.prototype.splice.apply(q, [index + 1, 0].concat(songs))
        queue = q
        originalQueue = originalQueue.concat(songs)
    }

    function playIndex(i) {
        if (i < 0 || i >= queue.length) return
        lastError = ""
        index = i
        _scrobbled = false
        audio.stop()
        var lp = localPathFor ? localPathFor(queue[i].id) : ""
        isLocal = lp.length > 0 || Api.mode === "local"
        audio.source = lp.length > 0 ? Api.fileUrl(lp) : Api.streamUrl(queue[i].id)
        audio.play()
        Api.scrobble(queue[i].id, false)
    }

    function toggle() {
        if (!current) return
        if (playing) audio.pause()
        else {
            if (audio.status === Audio.EndOfMedia || audio.source == "") playIndex(index)
            else audio.play()
        }
    }
    function play()  { if (current && !playing) toggle() }
    function pause() { if (playing) audio.pause() }
    function stop()  { audio.stop() }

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
        audio.seek(ms)
    }
    function seekBy(ms) { seek(audio.position + ms) }

    function _ended() {
        if (repeatMode === 2) { playIndex(index); return }
        if (index < queue.length - 1) playIndex(index + 1)
        else if (repeatMode === 1 && queue.length > 0) playIndex(0)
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
    }

    function cycleRepeat() { repeatMode = (repeatMode + 1) % 3 }

    function removeAt(i) {
        if (i < 0 || i >= queue.length) return
        var q = queue.slice()
        q.splice(i, 1)
        if (i < index) { queue = q; index = index - 1 }
        else if (i === index) {
            queue = q
            if (q.length === 0) { audio.stop(); index = -1 }
            else playIndex(Math.min(i, q.length - 1))
        } else queue = q
    }

    function clear() {
        audio.stop()
        audio.source = ""
        queue = []
        originalQueue = []
        index = -1
    }
}
