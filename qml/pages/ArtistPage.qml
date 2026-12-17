import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"
import "../downloads"

ListPage {
    id: page
    property string artistId
    property string artistName
    title: artistName
    description: albumCount > 0 ? Api.plural(albumCount, qsTr("album"), qsTr("albums")) : ""
    loading: true
    t9Enabled: false
    hasOptions: true

    property int albumCount: 0

    Component.onCompleted: {
        Api.getArtistAlbums(artistId, function (albums) {
            page.albumCount = albums.length
            if (albums.length > 0) {
                page.addRow({ kind: "action", itemId: "playall", title: qsTr("Play all"), icon: "image://theme/icon-m-play" })
                page.addRow({ kind: "action", itemId: "shuffle", title: qsTr("Shuffle all"), icon: "image://theme/icon-m-shuffle" })
                if (Api.canDownload)
                    page.addRow({ kind: "action", itemId: "download", title: qsTr("Download all albums"),
                                  subtitle: qsTr("Every album by %1, to play offline").arg(page.artistName),
                                  icon: "image://theme/icon-m-cloud-download" })
            }
            for (var i = 0; i < albums.length; i++) {
                var a = albums[i]
                page.addRow({
                    kind: "album", itemId: a.id, title: a.name,
                    subtitle: (a.year ? a.year + " · " : "") + Api.plural(a.songCount || 0, qsTr("track"), qsTr("tracks")),
                    coverArt: a.coverArt
                })
            }
            page.loading = false
        }, page.fail)
    }

    onActivated: {
        if (item.kind !== "action") { openAlbum(item.itemId); return }
        withArtist(artistId, function (songs) {
            if (item.itemId === "download") downloadSongs("artist", qsTr("%1 (all albums)").arg(artistName), songs)
            else playSongs(songs, 0, item.itemId === "shuffle")
        })
    }
    onOptionsRequested: {
        if (item.kind === "album") albumOptions(item.itemId, item.title, artistId, artistName)
        else artistOptions(artistId, artistName)
    }
}
