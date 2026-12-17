import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"

ListPage {
    id: page
    title: qsTr("Playlists")
    loading: true
    hasOptions: true
    emptyText: Api.mode === "local" ? qsTr("No playlists found.\n.m3u / .m3u8 files in your music folders show up here.")
                                    : qsTr("No playlists on the server")

    Component.onCompleted: {
        Api.getPlaylists(function (pls) {
            for (var i = 0; i < pls.length; i++) {
                var p = pls[i]
                page.addRow({
                    kind: "playlist", itemId: p.id, title: p.name,
                    subtitle: Api.plural(p.songCount || 0, qsTr("song"), qsTr("songs")) + (p.duration ? " · " + Api.fmtTime(p.duration) : ""),
                    coverArt: p.coverArt, icon: "image://theme/icon-m-media-playlists"
                })
            }
            page.loading = false
        }, page.fail)
    }

    onActivated: pageStack.push(Qt.resolvedUrl("TracksPage.qml"), { source: "playlist", sourceId: item.itemId })
    onOptionsRequested: playlistOptions(item.itemId, item.title)
}
