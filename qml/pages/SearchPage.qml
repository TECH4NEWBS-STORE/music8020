import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"
import "../downloads"

ListPage {
    id: page
    title: qsTr("Search")
    description: field.activeFocus ? qsTr("Type · results appear · OK or Down to pick") : qsTr("Up at top to edit search")
    emptyText: lastQuery.length > 0 ? qsTr("No results") : qsTr("Search artists, albums and songs")
    t9Enabled: false
    hasOptions: !field.activeFocus

    property string lastQuery: ""
    property var songs: []
    property int songOffset: 0
    property bool _jump: false     // move into the results once they arrive

    onStatusChanged: if (status === PageStatus.Active && items.count === 0) field.forceActiveFocus()

    // Results appear on their own shortly after typing stops.
    Timer {
        id: autoSearch
        interval: 1200
        onTriggered: {
            var q = field.text.trim()
            if (q.length >= 3 && q !== page.lastQuery) page.search(false)
        }
    }

    // D-pad centre: different phones send different codes
    function isSearchKey(k) {
        return k === Qt.Key_Select || k === Qt.Key_Execute || k === Qt.Key_Go || k === Qt.Key_Enter
            || k === Qt.Key_Return || k === Qt.Key_Search || k === Qt.Key_Down
    }

    // jumpToResults: move the cursor into the results (OK / Down) or keep typing (auto search)
    function search(jumpToResults) {
        if (jumpToResults) Qt.inputMethod.commit()      // include a letter still being composed
        var q = field.text.trim()
        if (q.length === 0) return
        autoSearch.stop()
        if (q === lastQuery && loading) { if (jumpToResults) _jump = true; return }
        if (q === lastQuery && items.count > 0) {
            if (jumpToResults) { list.currentIndex = 0; list.forceActiveFocus() }
            return
        }
        _jump = jumpToResults
        lastQuery = q
        items.clear()
        errorText = ""
        loading = true
        Api.search(q, function (r) {
            if (page.lastQuery !== q) return      // a newer search is on its way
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
            if (items.count > 0 && page._jump) { list.currentIndex = 0; list.forceActiveFocus() }
        }, function (e) { if (page.lastQuery === q) page.fail(e) })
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
        EnterKey.onClicked: page.search(true)
        onTextChanged: autoSearch.restart()
        Keys.onPressed: {
            if (page.isSearchKey(event.key)) {
                event.accepted = true
                if (!event.isAutoRepeat) page.search(true)
            }
        }
        // Return/Enter swallowed by the text editor still ends up here.
        Connections {
            target: field._editor !== undefined ? field._editor : null
            ignoreUnknownSignals: true
            onAccepted: page.search(true)
        }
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
