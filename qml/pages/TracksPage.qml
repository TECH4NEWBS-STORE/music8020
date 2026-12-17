import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"
import "../downloads"

// Album or playlist contents: action rows on top, then tracks.
// source: "album" | "playlist" (from the music source) | "local" (a downloaded album, works offline)
ListPage {
    id: page
    property string source: "album"
    property string sourceId
    property string localKey            // for source === "local"
    property var songs: []
    property int actionCount: 0
    property string albumArtist: ""
    property string artistId: ""
    property int downloaded: Downloads.revision >= 0 ? Downloads.countDownloaded(songs) : 0
    readonly property bool showDownloadRow: source === "local" || Api.canDownload || downloaded > 0

    loading: source !== "local"
    t9Enabled: false
    hasOptions: true
    showThumbs: source === "playlist"

    function downloadTitle() {
        if (source === "local") return qsTr("Delete download")
        if (!Downloads.available && Downloads.problem) return qsTr("Download (unavailable)")
        if (songs.length > 0 && downloaded === songs.length) return qsTr("Delete from phone")
        if (downloaded > 0) return qsTr("Download rest (%1/%2 saved)").arg(downloaded).arg(songs.length)
        return source === "playlist" ? qsTr("Download playlist") : qsTr("Download album")
    }

    function addActions() {
        addRow({ kind: "action", itemId: "play",    title: qsTr("Play"),         icon: "image://theme/icon-m-play" })
        addRow({ kind: "action", itemId: "shuffle", title: qsTr("Shuffle"),      icon: "image://theme/icon-m-shuffle" })
        addRow({ kind: "action", itemId: "next",    title: qsTr("Play next"),    icon: "image://theme/icon-m-next" })
        addRow({ kind: "action", itemId: "queue",   title: qsTr("Add to queue"), icon: "image://theme/icon-m-add" })
        actionCount = 4
        if (showDownloadRow) {
            addRow({ kind: "action", itemId: "download", title: downloadTitle(), icon: "image://theme/icon-m-cloud-download" })
            actionCount = 5
        }
    }

    function refreshSaved() {
        if (actionCount === 5) items.setProperty(4, "title", downloadTitle())
        for (var i = 0; i < songs.length && actionCount + i < items.count; i++)
            items.setProperty(actionCount + i, "saved", source !== "local" && !!Downloads.local[String(songs[i].id)])
    }
    onDownloadedChanged: refreshSaved()
    Connections { target: Downloads; onAvailableChanged: page.refreshSaved() }

    function addSongRows(list, multiDisc) {
        for (var i = 0; i < list.length; i++) {
            var s = list[i]
            var num = source !== "playlist" ? ((multiDisc ? (s.disc || 1) + "-" : "") + (s.track || i + 1) + ".  ") : ""
            addRow({
                kind: "song", itemId: s.id, title: num + s.title,
                subtitle: source === "playlist" ? (s.artist || "") + " · " + (s.album || "")
                                                : ((albumArtist && s.artist && s.artist !== albumArtist) ? s.artist : ""),
                meta: s.duration ? Api.fmtTime(s.duration) : "", coverArt: source === "playlist" ? s.coverArt : "",
                saved: source !== "local" && Api.mode !== "local" && !!Downloads.local[String(s.id)]
            })
        }
    }

    function isMultiDisc(list) {
        for (var t = 0; t < list.length; t++) if ((list[t].disc || 1) > 1) return true
        return false
    }
    function totalTime(list) {
        var total = 0
        for (var t = 0; t < list.length; t++) total += list[t].duration || 0
        return total
    }

    function loadLocal() {
        var albums = Downloads.albums(), a = null
        for (var i = 0; i < albums.length; i++) if (albums[i].key === localKey) { a = albums[i]; break }
        items.clear()
        actionCount = 0
        if (!a) { songs = []; errorText = qsTr("Nothing downloaded here any more"); return }
        title = a.album
        albumArtist = a.artist
        songs = a.songs.map(Downloads.songFromLocal)
        description = a.artist + " · " + Api.plural(songs.length, qsTr("track"), qsTr("tracks")) + " · " + qsTr("on phone")
        addActions()
        addSongRows(songs, isMultiDisc(songs))
        list.currentIndex = 0
    }

    function show(list, desc) {
        page.songs = list
        page.description = desc
        if (list.length > 0) addActions()
        addSongRows(list, isMultiDisc(list))
        page.loading = false
        page.list.currentIndex = 0      // OK right away plays it
    }

    Component.onCompleted: {
        if (source === "local") { loadLocal(); return }
        if (source === "album") {
            Api.getAlbum(sourceId, function (r) {
                var a = r.album
                page.title = a.name
                page.albumArtist = a.artist || ""
                page.artistId = a.artistId || ""
                show(r.songs, (a.artist || "") + (a.year ? " · " + a.year : "") + " · "
                              + Api.plural(r.songs.length, qsTr("track"), qsTr("tracks"))
                              + (totalTime(r.songs) ? " · " + Api.fmtTime(totalTime(r.songs)) : ""))
            }, page.fail)
        } else {
            Api.getPlaylist(sourceId, function (r) {
                page.title = r.playlist.name
                show(r.songs, Api.plural(r.songs.length, qsTr("track"), qsTr("tracks"))
                              + (totalTime(r.songs) ? " · " + Api.fmtTime(totalTime(r.songs)) : ""))
            }, page.fail)
        }
    }

    function collectionKind() { return source === "playlist" ? "playlist" : "album" }

    function doAction(a) {
        if (a === "play") playSongs(songs, 0, false)
        else if (a === "shuffle") playSongs(songs, 0, true)
        else if (a === "next") { Player.playNext(songs); page.toast(qsTr("Playing next")) }
        else if (a === "queue") { Player.enqueue(songs); page.toast(qsTr("Added to queue")) }
        else if (a === "download") {
            if (!Downloads.available) { page.toast(Downloads.problem || qsTr("Downloads are starting up, try again")); return }
            if (source === "local" || (songs.length > 0 && downloaded === songs.length))
                confirmDelete(page.title, songs, function () { if (source === "local") pageStack.pop() })
            else downloadSongs(collectionKind(), page.title, songs)
        }
    }

    onActivated: {
        if (item.kind === "action") doAction(item.itemId)
        else playSongs(songs, index - actionCount, false)
    }

    onOptionsRequested: {
        if (item.kind === "song") {
            var i = index - actionCount
            var s = songs[i]
            songOptions(s, { inAlbum: source !== "playlist",
                             play: function () { page.playSongs(page.songs, i, false) } })
        } else {
            // whole album / playlist
            var o = _collectionOptions(collectionKind(), songs)
            if (source === "album" && artistId)
                o.push({ id: "artist", title: qsTr("Go to artist"), icon: "image://theme/icon-m-media-artists" })
            showOptions(page.title, page.description, o, function (id) {
                if (id === "artist") openArtist(page.artistId, page.albumArtist)
                else if (id === "delete") confirmDelete(page.title, page.songs, function () { if (page.source === "local") pageStack.pop() })
                else _collectionAct(id, collectionKind(), page.title, page.songs)
            })
        }
    }

    Connections {
        target: Downloads
        onLocalChanged: if (page.source === "local") page.loadLocal()
    }
}
