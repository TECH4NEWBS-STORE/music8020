import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"

// Album artists only: artists that have at least one album credited to them
// (featured / track-only artists have no albums of their own and are skipped).
ListPage {
    id: page
    title: qsTr("Album Artists")
    description: items.count > 0 ? qsTr("%1 artists · 2–9 jump to letter").arg(items.count) : ""
    showThumbs: false
    loading: true
    hasOptions: true
    emptyText: Api.mode === "local" && Api.scanning ? qsTr("Scanning your music…") : qsTr("No album artists found")

    function load() {
        items.clear()
        errorText = ""
        loading = true
        Api.getArtists(function (list) {
            for (var i = 0; i < list.length; i++) {
                var a = list[i]
                page.addRow({ kind: "artist", itemId: a.id, title: a.name,
                              meta: a.albumCount > 0 ? String(a.albumCount) : "", coverArt: a.coverArt })
            }
            page.loading = false
        }, page.fail)
    }
    Component.onCompleted: load()
    Connections { target: Api; onLibraryRevisionChanged: if (Api.mode === "local") page.load() }

    onActivated: openArtist(item.itemId, item.title)
    onOptionsRequested: artistOptions(item.itemId, item.title)
}
