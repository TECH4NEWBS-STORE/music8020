import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"

// Paged album list. Loads more as you scroll down.
ListPage {
    id: page
    property string listType: "alphabeticalByName"
    property int pageSize: 100
    property bool done: false
    loading: true
    hasOptions: true
    t9Enabled: listType === "alphabeticalByName"
    emptyText: Api.mode === "local" && Api.scanning ? qsTr("Scanning your music…") : qsTr("No albums")
    description: items.count > 0 ? (t9Enabled ? qsTr("%1 albums · 2–9 jump to letter").arg(items.count + (done ? "" : "+"))
                                              : qsTr("%1 albums").arg(items.count + (done ? "" : "+"))) : ""

    function loadMore() {
        if (done) return
        page.loading = true
        Api.getAlbums(listType, items.count, pageSize, function (albums) {
            for (var i = 0; i < albums.length; i++) {
                var a = albums[i]
                page.addRow({ kind: "album", itemId: a.id, title: a.name,
                              subtitle: (a.artist || "") + (a.year ? " · " + a.year : ""), coverArt: a.coverArt })
            }
            if (albums.length < pageSize || listType === "random") done = true
            page.loading = false
            // For A–Z, keep pulling pages in the background so letter-jump sees everything.
            if (!done && listType === "alphabeticalByName") loadMore()
        }, page.fail)
    }
    function reload() { items.clear(); done = false; errorText = ""; loadMore() }

    Component.onCompleted: loadMore()
    onNearEnd: if (!loading) loadMore()
    Connections { target: Api; onLibraryRevisionChanged: if (Api.mode === "local") page.reload() }

    onActivated: openAlbum(item.itemId)
    onOptionsRequested: albumOptions(item.itemId, item.title)
}
