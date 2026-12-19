import QtQuick 2.0
import Sailfish.Silica 1.0
import "../api"
import "../player"
import "../downloads"

// Base for every browsing screen: compact header, keypad list, now-playing strip.
Page {
    id: page

    property alias title: header.title
    property alias description: header.description
    property alias list: focusList
    property alias header: header
    property alias items: itemsModel
    property bool loading: false
    property string errorText: ""
    property string emptyText: qsTr("Nothing here")
    property bool showThumbs: true
    property bool t9Enabled: true
    property bool backToSystem: false    // set on the home screen: Back closes the app

    property bool hasOptions: false      // shows the "Options" label; pages handle optionsRequested
    readonly property bool isListPage: true

    signal activated(int index, var item)
    signal optionsRequested(int index, var item)
    signal nearEnd()

    allowedOrientations: Orientation.Portrait

    // Helper so every row has every role (ListModel needs a fixed schema).
    function addRow(o) {
        itemsModel.append({
            kind: o.kind || "", itemId: o.itemId !== undefined ? String(o.itemId) : "",
            title: o.title || "", subtitle: o.subtitle || "", meta: o.meta || "",
            coverArt: o.coverArt ? String(o.coverArt) : "", icon: o.icon || "", saved: o.saved === true
        })
    }

    function fail(msg) {
        loading = false
        errorText = msg
    }

    // Back that cooperates with Sailfish's own back key: wait a moment and only
    // pop if the system hasn't already started leaving this page.
    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: {
            if (page.status === PageStatus.Active && !pageStack.busy
                    && pageStack.currentPage === page && pageStack.depth > 1)
                pageStack.pop()
        }
    }

    function openNowPlaying() {
        if (!Player.current) return
        var existing = pageStack.find(function (p) { return p.isNowPlaying === true })
        if (existing) pageStack.pop(existing)
        else pageStack.push(Qt.resolvedUrl("../pages/NowPlayingPage.qml"))
    }

    // Run fn once this page is the active page again (e.g. after a menu closes),
    // so it can safely push new pages.
    property var _whenActive: []
    function runWhenActive(fn) {
        if (status === PageStatus.Active && !pageStack.busy) fn()
        else _whenActive = _whenActive.concat([fn])
    }
    Timer {
        id: whenActiveTimer
        interval: 50
        onTriggered: {
            if (pageStack.busy) { restart(); return }
            var l = page._whenActive
            page._whenActive = []
            for (var i = 0; i < l.length; i++) l[i]()
        }
    }

    onStatusChanged: {
        if (status === PageStatus.Active) {
            focusList.forceActiveFocus()
            if (_whenActive.length > 0) whenActiveTimer.restart()
        }
    }

    // ---------- options menu ----------
    // options: [{id, title, icon?}], handler(id) runs after the menu has closed.
    function showOptions(menuTitle, subtitle, options, handler) {
        pageStack.push(Qt.resolvedUrl("../pages/OptionsPage.qml"),
                       { title: menuTitle, description: subtitle, options: options, owner: page, handler: handler })
    }
    function _optionsAt(i) {
        if (i >= 0 && i < itemsModel.count && page.status === PageStatus.Active) page.optionsRequested(i, itemsModel.get(i))
    }

    // ---------- shared actions ----------
    function playSongs(songs, start, shuffled) {
        if (!songs || songs.length === 0) { toast(qsTr("No songs")); return }
        Player.playList(songs, start || 0, shuffled === true)
        openNowPlaying()
    }
    function _failToast(e) { page.loading = false; page.toast(e) }
    function withAlbum(id, fn) {
        page.loading = true
        Api.getAlbum(id, function (r) { page.loading = false; fn(r.songs, r.album) }, _failToast)
    }
    function withPlaylist(id, fn) {
        page.loading = true
        Api.getPlaylist(id, function (r) { page.loading = false; fn(r.songs, r.playlist) }, _failToast)
    }
    function withArtist(id, fn) {
        page.loading = true
        Api.getArtistSongs(id, function (songs, n) { page.loading = false; fn(songs, n) }, _failToast)
    }
    function downloadSongs(kind, name, songs) {
        if (!Downloads.available) { toast(Downloads.problem || qsTr("Downloads are starting up, try again")); return }
        Downloads.download(kind, name, songs)
    }
    function confirmDelete(name, songs, after) {
        var n = Downloads.countDownloaded(songs)
        pageStack.push(Qt.resolvedUrl("../pages/ConfirmPage.qml"), {
            question: qsTr("Delete %1 from the phone?").arg(name),
            detail: Api.plural(n, qsTr("downloaded song"), qsTr("downloaded songs")),
            yesAction: function () { Downloads.remove(songs, after) }
        })
    }
    function openAlbum(id) { pageStack.push(Qt.resolvedUrl("../pages/TracksPage.qml"), { source: "album", sourceId: id }) }
    function openArtist(id, name) { pageStack.push(Qt.resolvedUrl("../pages/ArtistPage.qml"), { artistId: id, artistName: name }) }

    // Menus for one song / album / artist / playlist.
    function songOptions(song, extra) {
        var o = [{ id: "play", title: qsTr("Play"), icon: "image://theme/icon-m-play" },
                 { id: "next", title: qsTr("Play next"), icon: "image://theme/icon-m-next" },
                 { id: "queue", title: qsTr("Add to queue"), icon: "image://theme/icon-m-add" }]
        var saved = !!Downloads.local[String(song.id)]
        if (Api.canDownload && !saved) o.push({ id: "download", title: qsTr("Download song"), icon: "image://theme/icon-m-cloud-download" })
        if (saved) o.push({ id: "delete", title: qsTr("Delete from phone"), icon: "image://theme/icon-m-delete" })
        if (song.albumId && (!extra || !extra.inAlbum)) o.push({ id: "album", title: qsTr("Go to album"), icon: "image://theme/icon-m-media-albums" })
        if (song.artistId) o.push({ id: "artist", title: qsTr("Go to artist"), icon: "image://theme/icon-m-media-artists" })
        if (extra && extra.more) o = o.concat(extra.more)
        showOptions(song.title, song.artist, o, function (id) {
            if (id === "play") { if (extra && extra.play) extra.play(); else playSongs([song], 0) }
            else if (id === "next") { Player.playNext([song]); toast(qsTr("Playing next")) }
            else if (id === "queue") { Player.enqueue([song]); toast(qsTr("Added to queue")) }
            else if (id === "download") downloadSongs("song", song.title, [song])
            else if (id === "delete") confirmDelete(song.title, [song])
            else if (id === "album") openAlbum(song.albumId)
            else if (id === "artist") openArtist(song.artistId, song.albumArtist || song.artist)
            else if (extra && extra.handler) extra.handler(id)
        })
    }

    function _collectionOptions(kind, songs) {
        var o = [{ id: "play", title: qsTr("Play"), icon: "image://theme/icon-m-play" },
                 { id: "shuffle", title: qsTr("Shuffle"), icon: "image://theme/icon-m-shuffle" },
                 { id: "next", title: qsTr("Play next"), icon: "image://theme/icon-m-next" },
                 { id: "queue", title: qsTr("Add to queue"), icon: "image://theme/icon-m-add" }]
        var have = songs ? Downloads.countDownloaded(songs) : 0
        if (Api.canDownload && (!songs || have < songs.length))
            o.push({ id: "download", icon: "image://theme/icon-m-cloud-download",
                     title: have > 0 ? qsTr("Download rest (%1/%2 saved)").arg(have).arg(songs.length)
                          : kind === "playlist" ? qsTr("Download playlist")
                          : kind === "artist" ? qsTr("Download all") : qsTr("Download album") })
        if (have > 0) o.push({ id: "delete", title: qsTr("Delete from phone"), icon: "image://theme/icon-m-delete" })
        return o
    }
    function _collectionAct(id, kind, name, songs) {
        if (id === "play") playSongs(songs, 0, false)
        else if (id === "shuffle") playSongs(songs, 0, true)
        else if (id === "next") { Player.playNext(songs); toast(qsTr("Playing next")) }
        else if (id === "queue") { Player.enqueue(songs); toast(qsTr("Added to queue")) }
        else if (id === "download") downloadSongs(kind, name, songs)
        else if (id === "delete") confirmDelete(name, songs)
    }

    // albumId -> menu (fetches the songs first so "Download"/"Delete" are accurate)
    function albumOptions(albumId, name, artistId, artistName) {
        withAlbum(albumId, function (songs, album) {
            var o = _collectionOptions("album", songs)
            var aid = artistId || album.artistId
            if (aid) o.push({ id: "artist", title: qsTr("Go to artist"), icon: "image://theme/icon-m-media-artists" })
            showOptions(album.name || name, album.artist || artistName || "", o, function (id) {
                if (id === "artist") openArtist(aid, album.artist || artistName)
                else _collectionAct(id, "album", album.name || name, songs)
            })
        })
    }
    function playlistOptions(id, name) {
        withPlaylist(id, function (songs, pl) {
            showOptions(pl.name || name, Api.plural(songs.length, qsTr("song"), qsTr("songs")),
                        _collectionOptions("playlist", songs), function (a) { _collectionAct(a, "playlist", pl.name || name, songs) })
        })
    }
    // Whole catalogue of an album artist.
    function artistOptions(artistId, name) {
        withArtist(artistId, function (songs, nAlbums) {
            var o = _collectionOptions("artist", songs)
            o[0].title = qsTr("Play all")
            o[1].title = qsTr("Shuffle all")
            showOptions(name, Api.plural(nAlbums, qsTr("album"), qsTr("albums")) + " · "
                              + Api.plural(songs.length, qsTr("song"), qsTr("songs")),
                        o, function (a) { _collectionAct(a, "artist", qsTr("%1 (all albums)").arg(name), songs) })
        })
    }

    ListModel { id: itemsModel }

    CompactHeader {
        id: header
        busy: page.loading && itemsModel.count > 0
        showOptions: page.hasOptions && itemsModel.count > 0
        onOptionsClicked: page._optionsAt(focusList.currentIndex)
    }

    FocusList {
        id: focusList
        anchors {
            top: header.bottom; bottom: mini.top
            left: parent.left; right: parent.right
        }
        model: itemsModel
        t9Enabled: page.t9Enabled
        backToSystem: page.backToSystem
        delegate: RowDelegate { showThumb: page.showThumbs }
        // Ignore OK while this page is sliding in/out (focus can linger on a leaving page).
        onActivated: if (page.status === PageStatus.Active) page.activated(index, itemsModel.get(index))
        onBackRequested: page.goBack()
        onNowPlayingRequested: page.openNowPlaying()
        onNearEnd: page.nearEnd()
        onOptionsRequested: page._optionsAt(index)

        ViewPlaceholder {
            enabled: focusList.count === 0 && !page.loading
            text: page.errorText.length > 0 ? page.errorText : page.emptyText
            hintText: page.errorText.length > 0 ? qsTr("Press Left to go back") : ""
        }
    }

    BusyIndicator {
        anchors.centerIn: focusList
        size: BusyIndicatorSize.Large
        running: page.loading && itemsModel.count === 0
    }

    Rectangle {
        id: toastItem
        function show(t) { toastLabel.text = t; opacity = 1; toastTimer.restart() }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.itemSizeSmall * 1.5 }
        width: toastLabel.width + Theme.paddingLarge * 2
        height: toastLabel.height + Theme.paddingMedium * 2
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightDimmerColor, 0.95)
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { FadeAnimation {} }
        Label { id: toastLabel; anchors.centerIn: parent; width: Math.min(implicitWidth, page.width - Theme.paddingLarge * 4)
                wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
        Timer { id: toastTimer; interval: 2500; onTriggered: toastItem.opacity = 0 }
    }

    function toast(t) { toastItem.show(t) }
    Connections {
        target: Downloads
        onMessage: if (page.status === PageStatus.Active) page.toast(text)
    }

    MiniPlayer {
        id: mini
        anchors.bottom: parent.bottom
        onOpen: page.openNowPlaying()
    }
}
