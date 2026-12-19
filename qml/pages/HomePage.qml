import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"
import "../downloads"

ListPage {
    id: page
    readonly property bool isHome: true
    title: "Music"
    description: !Api.configured ? qsTr("No music source yet")
                 : (Api.mode === "local" && Api.scanning) ? qsTr("Scanning music… %1 songs").arg(Api.scanCount)
                 : (Api.mode === "local" && Api.scanError) ? Api.scanError
                 : connStatus !== "" ? connStatus
                 : Api.sourceName()
    showThumbs: true
    t9Enabled: false
    backToSystem: true

    property string connStatus: ""
    property bool _firstRunShown: false

    readonly property var listTitles: ({
        newest: qsTr("Recently Added"), recent: qsTr("Recently Played"), frequent: qsTr("Most Played"),
        starred: qsTr("Favourite Albums"), random: qsTr("Random Albums")
    })
    readonly property var listIcons: ({
        newest: "image://theme/icon-m-new", recent: "image://theme/icon-m-history", frequent: "image://theme/icon-m-like",
        starred: "image://theme/icon-m-favorite", random: "image://theme/icon-m-shuffle"
    })

    function build() {
        var keep = list.currentIndex
        items.clear()
        if (!Api.configured) {
            addRow({ kind: "nav", itemId: "setup", title: qsTr("Choose your music"),
                     subtitle: qsTr("Phone / SD card, Subsonic or Jellyfin"), icon: "image://theme/icon-m-music" })
        } else {
            addRow({ kind: "nav", itemId: "artists",   title: qsTr("Album Artists"),  icon: "image://theme/icon-m-media-artists" })
            addRow({ kind: "nav", itemId: "albums",    title: qsTr("Albums A–Z"),     icon: "image://theme/icon-m-media-albums" })
            addRow({ kind: "nav", itemId: "playlists", title: qsTr("Playlists"),      icon: "image://theme/icon-m-media-playlists" })
            var lists = Api.albumLists()
            for (var i = 0; i < lists.length; i++)
                addRow({ kind: "nav", itemId: lists[i], title: listTitles[lists[i]], icon: listIcons[lists[i]] })
            addRow({ kind: "nav", itemId: "mix", title: qsTr("Shuffle Library"), subtitle: qsTr("100 random songs"),
                     icon: "image://theme/icon-m-shuffle" })
        }
        if (Api.canDownload || Downloads.count > 0)
            addRow({ kind: "nav", itemId: "downloads", title: qsTr("Downloads"), subtitle: downloadsSubtitle(),
                     icon: "image://theme/icon-m-cloud-download" })
        if (Api.configured)
            addRow({ kind: "nav", itemId: "search", title: qsTr("Search"), icon: "image://theme/icon-m-search" })
        addRow({ kind: "nav", itemId: "settings", title: qsTr("Settings"), subtitle: Api.modeName(),
                 icon: "image://theme/icon-m-developer-mode" })
        list.currentIndex = Math.max(0, Math.min(keep, items.count - 1))
    }

    function downloadsSubtitle() {
        var jobs = Downloads.jobs
        for (var i = 0; i < jobs.length; i++)
            if (!jobs[i].finished) return qsTr("Downloading %1 · %2/%3").arg(jobs[i].name).arg(jobs[i].done).arg(jobs[i].total)
        var n = Downloads.count
        return n > 0 ? qsTr("%1 songs on this phone · plays offline").arg(n) : qsTr("Save songs, albums & playlists to phone or SD")
    }
    Connections {
        target: Downloads
        onRevisionChanged: {
            var has = false
            for (var i = 0; i < page.items.count; i++)
                if (page.items.get(i).itemId === "downloads") { has = true; page.items.setProperty(i, "subtitle", page.downloadsSubtitle()) }
            if (!has && Downloads.count > 0) page.build()
        }
    }

    function ping() {
        connStatus = ""
        if (!Api.configured || !Api.isServer) return
        page.connStatus = qsTr("Connecting…")
        Api.ping(function () {
            page.connStatus = ""
        }, function (err) {
            page.connStatus = qsTr("Offline: %1").arg(err)
        })
    }

    Component.onCompleted: { build(); ping() }

    Connections {
        target: Api
        onSourceChanged: { page.build(); page.ping() }
        onConfiguredChanged: page.build()
        onLoadedChanged: { page.build(); page.ping() }
    }

    Timer {
        // First launch: show the source picker once the page is up.
        interval: 400; running: Api.loaded && !Api.configured && Api.mode === "" && !page._firstRunShown; repeat: false
        onTriggered: { page._firstRunShown = true; pageStack.push(Qt.resolvedUrl("SetupPage.qml"), { firstRun: true }) }
    }

    onActivated: {
        var id = item.itemId
        if (id === "setup") pageStack.push(Qt.resolvedUrl("SetupPage.qml"))
        else if (id === "artists") pageStack.push(Qt.resolvedUrl("ArtistsPage.qml"))
        else if (id === "playlists") pageStack.push(Qt.resolvedUrl("PlaylistsPage.qml"))
        else if (id === "albums") pageStack.push(Qt.resolvedUrl("AlbumsPage.qml"), { listType: "alphabeticalByName", title: item.title })
        else if (listTitles[id] !== undefined)
            pageStack.push(Qt.resolvedUrl("AlbumsPage.qml"), { listType: id, title: item.title })
        else if (id === "mix") {
            page.loading = true
            Api.randomSongs(100, function (songs) {
                page.loading = false
                page.playSongs(songs, 0, false)
            }, function (e) { page.loading = false; page.toast(e) })
        }
        else if (id === "downloads") pageStack.push(Qt.resolvedUrl("DownloadsPage.qml"))
        else if (id === "search") pageStack.push(Qt.resolvedUrl("SearchPage.qml"))
        else if (id === "settings") pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
    }
}
