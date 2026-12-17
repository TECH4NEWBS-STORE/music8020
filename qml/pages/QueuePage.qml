import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"

ListPage {
    id: page
    title: qsTr("Queue")
    description: Player.queue.length > 0 ? Api.plural(Player.queue.length, qsTr("song"), qsTr("songs")) + qsTr(" · OK plays · 7 removes") : ""
    emptyText: qsTr("Queue is empty")
    t9Enabled: false
    hasOptions: true

    function rebuild() {
        var keep = list.currentIndex
        items.clear()
        for (var i = 0; i < Player.queue.length; i++) {
            var s = Player.queue[i]
            addRow({ kind: "song", itemId: s.id, title: s.title, subtitle: s.artist,
                     meta: s.duration ? Api.fmtTime(s.duration) : "", coverArt: s.coverArt })
        }
        list.currentIndex = Math.max(0, Math.min(keep, items.count - 1))
    }

    Component.onCompleted: {
        rebuild()
        list.currentIndex = Math.max(0, Player.index)
        list.positionViewAtIndex(list.currentIndex, ListView.Center)
    }
    Connections { target: Player; onQueueChanged: page.rebuild() }

    onActivated: Player.playIndex(index)
    onOptionsRequested: {
        var i = index
        songOptions(Player.queue[i], {
            play: function () { Player.playIndex(i) },
            more: [{ id: "remove", title: qsTr("Remove from queue"), icon: "image://theme/icon-m-remove" }],
            handler: function (id) { if (id === "remove") Player.removeAt(i) }
        })
    }

    // 7 = remove selected song from the queue
    Keys.onPressed: {
        if (event.key === Qt.Key_7 && list.count > 0) { Player.removeAt(list.currentIndex); event.accepted = true }
    }
}
