import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"
import "../downloads"

ListPage {
    id: page
    title: qsTr("Search")
    description: field.activeFocus ? qsTr("Type, then OK · Down for results") : qsTr("Up at top to edit search")
    emptyText: lastQuery.length > 0 ? qsTr("No results") : qsTr("Search artists, albums and songs")
    t9Enabled: false
    hasOptions: !field.activeFocus

    property string lastQuery: ""
    property var songs: []
    property int songOffset: 0

    onStatusChanged: if (status === PageStatus.Active && items.count === 0) field.forceActiveFocus()

    function search() {
        var q = field.text.trim()
        if (q.length === 0) return
        lastQuery = q
        items.clear()
        errorText = ""
        loading = true
        Api.search(q, function (r) {
            var i
            for (i = 0; i < r.artists.length; i++)
                page.addRow({ kind: "artist", itemId: r.artists[i].id, title: r.artists[i].name,
                              subtitle: qsTr("Artist"), coverArt: r.artists[i].coverArt, icon: "image://theme/icon-m-media-artists" })
            for (i = 0; i < r.albums.length; i++)
                page.addRow({ kind: "album", itemId: r.albums[i].id, title: r.albums[i].name,
                              subtitle: qsTr("Album · %1").arg(r.albums[i].artist || ""), coverArt: r.albums[i].coverArt })
            page.songOffset = items.count
            page.songs = r.songs
            for (i = 0; i < r.songs.length; i++)
                page.addRow({ kind: "song", itemId: r.songs[i].id, title: r.songs[i].title,
                              subtitle: qsTr("Song · %1").arg(r.songs[i].artist || ""),
                              meta: r.songs[i].duration ? Api.fmtTime(r.songs[i].duration) : "",
                              coverArt: r.songs[i].coverArt,
                              saved: Api.mode !== "local" && !!Downloads.local[String(r.songs[i].id)] })
            page.loading = false
            if (items.count > 0) { list.currentIndex = 0; list.forceActiveFocus() }
        }, page.fail)
    }

    Component.onCompleted: {
        list.wrap = false
        list.anchors.top = field.bottom
    }
    Connections { target: page.list; onUpAtTop: field.forceActiveFocus() }

    SearchField {
        id: field
        anchors.top: page.header.bottom
        width: parent.width
        placeholderText: qsTr("Search")
        inputMethodHints: Qt.ImhNoPredictiveText
        EnterKey.iconSource: "image://theme/icon-m-search"
        EnterKey.onClicked: page.search()
        Keys.onReturnPressed: page.search()
        Keys.onEnterPressed: page.search()
        Keys.onDownPressed: if (items.count > 0) list.forceActiveFocus()
        // Escape/Back always leave; with an empty box Left/Backspace do too.
        Keys.onReleased: {
            var k = event.key
            if (event.isAutoRepeat) return
            if (k === Qt.Key_Escape || k === Qt.Key_Back
                    || (text.length === 0 && (k === Qt.Key_Left || k === Qt.Key_Backspace))) {
                event.accepted = true
                page.goBack()
            }
        }
    }

    onActivated: {
        if (item.kind === "artist") openArtist(item.itemId, item.title)
        else if (item.kind === "album") openAlbum(item.itemId)
        else if (item.kind === "song") playSongs(songs, index - songOffset, false)
    }
    onOptionsRequested: {
        if (item.kind === "artist") artistOptions(item.itemId, item.title)
        else if (item.kind === "album") albumOptions(item.itemId, item.title)
        else if (item.kind === "song") {
            var i = index - songOffset
            songOptions(songs[i], { play: function () { page.playSongs(page.songs, i, false) } })
        }
    }
}
