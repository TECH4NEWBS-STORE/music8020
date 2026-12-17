import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"

// Settings → Music folders: the folders the local library is built from.
ListPage {
    id: page
    title: qsTr("Music folders")
    description: Api.scanning ? qsTr("Scanning… %1 songs").arg(Api.scanCount)
                              : qsTr("%1 songs · OK on a folder removes it").arg(Api.scanCount)
    t9Enabled: false

    function build() {
        var keep = list.currentIndex
        items.clear()
        addRow({ kind: "action", itemId: "add", title: qsTr("Add a folder"), subtitle: qsTr("Phone storage or SD card"),
                 icon: "image://theme/icon-m-add" })
        addRow({ kind: "action", itemId: "rescan", title: qsTr("Rescan now"), subtitle: qsTr("Pick up new or changed files"),
                 icon: "image://theme/icon-m-refresh" })
        for (var i = 0; i < Api.localFolders.length; i++)
            addRow({ kind: "dir", itemId: Api.localFolders[i], title: Api._shortPath(Api.localFolders[i]),
                     icon: "image://theme/icon-m-folder" })
        list.currentIndex = Math.max(0, Math.min(keep, items.count - 1))
    }
    Component.onCompleted: build()
    Connections { target: Api; onLocalFoldersChanged: page.build() }

    onActivated: {
        if (item.itemId === "add") {
            pageStack.push(Qt.resolvedUrl("FolderPickerPage.qml"), {
                returnTo: page,
                picked: function (path) {
                    var l = Api.localFolders.slice()
                    for (var i = 0; i < l.length; i++) if (l[i] === path) { page.toast(qsTr("Already added")); return }
                    l.push(path)
                    Api.setLocalFolders(l)
                    page.toast(qsTr("Added · scanning"))
                }
            })
        } else if (item.itemId === "rescan") {
            Api.startScan()
            page.toast(qsTr("Scanning…"))
        } else if (item.kind === "dir") {
            var p = item.itemId
            pageStack.push(Qt.resolvedUrl("ConfirmPage.qml"), {
                question: qsTr("Stop using this folder?"), detail: qsTr("%1 · the files are not deleted").arg(item.title),
                yesText: qsTr("Remove"),
                yesAction: function () {
                    var l = Api.localFolders.filter(function (x) { return x !== p })
                    Api.setLocalFolders(l)
                }
            })
        }
    }
}
