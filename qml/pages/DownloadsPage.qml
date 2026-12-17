import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"
import "../downloads"

// Active downloads on top, then every downloaded album (playable offline).
ListPage {
    id: page
    title: qsTr("Downloads")
    description: Downloads.available ? Downloads.locationLabel(Api.downloadLocation) + " · " + Downloads.locationPath(Api.downloadLocation)
                                     : (Downloads.problem || qsTr("Starting…"))
    emptyText: Downloads.available ? qsTr("Nothing downloaded yet.\nOpen an album, artist or playlist and pick “Download”, or press Options on a song.")
                                   : (Downloads.problem || qsTr("Starting…"))
    t9Enabled: false
    hasOptions: true
    property var albumList: []

    function rebuild() {
        var keep = list.currentIndex
        items.clear()
        var jobs = Downloads.jobs, anyDone = false
        for (var i = jobs.length - 1; i >= 0; i--) {
            var j = jobs[i]
            if (j.finished) anyDone = true
            addRow({
                kind: "job", itemId: j.id, title: j.name, icon: "image://theme/icon-m-cloud-download",
                subtitle: j.finished ? (j.failed > 0 ? qsTr("Done, %1 failed: %2").arg(j.failed).arg(j.error) : qsTr("Done"))
                                     : (j.current ? qsTr("Saving: %1").arg(j.current) : qsTr("Waiting…")),
                meta: (j.done + (j.failed || 0)) + "/" + j.total
            })
        }
        if (Downloads.busy) addRow({ kind: "action", itemId: "cancel", title: qsTr("Stop downloads") })
        if (anyDone) addRow({ kind: "action", itemId: "clear", title: qsTr("Clear finished") })
        albumList = Downloads.albums()
        if (albumList.length > 0) {
            addRow({ kind: "action", itemId: "playall", title: qsTr("Play all downloads"), icon: "image://theme/icon-m-play" })
            addRow({ kind: "action", itemId: "shuffleall", title: qsTr("Shuffle all downloads"), icon: "image://theme/icon-m-shuffle" })
        }
        for (var a = 0; a < albumList.length; a++) {
            var al = albumList[a]
            addRow({ kind: "localalbum", itemId: al.key, title: al.album,
                     subtitle: al.artist + " · " + Api.plural(al.songs.length, qsTr("song"), qsTr("songs")),
                     coverArt: al.cover ? "file://" + al.cover : "" })
        }
        list.currentIndex = Math.max(0, Math.min(keep, items.count - 1))
    }

    function allSongs() {
        var out = []
        for (var a = 0; a < albumList.length; a++) out = out.concat(albumList[a].songs.map(Downloads.songFromLocal))
        return out
    }

    Component.onCompleted: { Downloads.refreshIndex(); rebuild() }
    Connections { target: Downloads; onRevisionChanged: page.rebuild() }

    onActivated: {
        if (item.kind === "localalbum") pageStack.push(Qt.resolvedUrl("TracksPage.qml"), { source: "local", localKey: item.itemId })
        else if (item.itemId === "cancel") Downloads.cancelAll()
        else if (item.itemId === "clear") Downloads.clearFinished()
        else if (item.itemId === "playall") playSongs(allSongs(), 0, false)
        else if (item.itemId === "shuffleall") playSongs(allSongs(), 0, true)
    }
    function albumByKey(k) {
        for (var a = 0; a < albumList.length; a++) if (albumList[a].key === k) return albumList[a]
        return null
    }
    onOptionsRequested: {
        if (item.kind !== "localalbum") return
        var al = albumByKey(item.itemId)
        if (!al) return
        var songs = al.songs.map(Downloads.songFromLocal)
        var o = [{ id: "play", title: qsTr("Play"), icon: "image://theme/icon-m-play" },
                 { id: "shuffle", title: qsTr("Shuffle"), icon: "image://theme/icon-m-shuffle" },
                 { id: "next", title: qsTr("Play next"), icon: "image://theme/icon-m-next" },
                 { id: "queue", title: qsTr("Add to queue"), icon: "image://theme/icon-m-add" },
                 { id: "delete", title: qsTr("Delete from phone"), icon: "image://theme/icon-m-delete" }]
        showOptions(al.album, al.artist, o, function (id) { page._collectionAct(id, "album", al.album, songs) })
    }
}
