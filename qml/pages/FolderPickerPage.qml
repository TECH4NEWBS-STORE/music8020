import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../py"

// Browse to a music folder on the phone or an SD card. One page per folder level,
// so Left / Back goes up a level. The first row picks the folder shown.
ListPage {
    id: page
    property string path: ""          // "" = list of storage places
    property var returnTo: null       // ListPage to go back to once a folder is picked
    property var picked: null         // function (path)
    property int audioHere: 0

    title: path === "" ? qsTr("Choose music folder") : path.replace(/^.*\//, "")
    description: path === "" ? qsTr("Phone storage or SD card") : Api._shortPath(path)
    loading: true
    t9Enabled: path !== ""
    showThumbs: true
    emptyText: path === "" ? qsTr("No storage found") : qsTr("No folders here")

    Component.onCompleted: {
        if (path === "") {
            Py.call("roots", [], function (roots) {
                for (var i = 0; i < roots.length; i++)
                    page.addRow({ kind: "dir", itemId: roots[i].path, title: roots[i].label,
                                  subtitle: Api._shortPath(roots[i].path),
                                  icon: roots[i].label.indexOf("SD") === 0 ? "image://theme/icon-m-sd-card" : "image://theme/icon-m-phone" })
                page.loading = false
            }, page.fail)
            return
        }
        Py.call("list_dirs", [path], function (r) {
            if (!r.ok) { page.fail(r.error); return }
            page.audioHere = r.audio
            page.addRow({ kind: "action", itemId: "use", title: qsTr("Use this folder"),
                          subtitle: r.audio > 0 ? qsTr("%1 songs here, plus everything in sub-folders").arg(r.audio)
                                                : qsTr("Includes everything in its sub-folders"),
                          icon: "image://theme/icon-m-accept" })
            for (var i = 0; i < r.dirs.length; i++)
                page.addRow({ kind: "dir", itemId: r.dirs[i].path, title: r.dirs[i].name, icon: "image://theme/icon-m-folder" })
            page.loading = false
            page.list.currentIndex = 0
        }, page.fail)
    }

    onActivated: {
        if (item.kind === "dir")
            pageStack.push(Qt.resolvedUrl("FolderPickerPage.qml"), { path: item.itemId, returnTo: returnTo, picked: picked })
        else if (item.itemId === "use" && returnTo) {
            var fn = picked, p = path
            returnTo.runWhenActive(function () { fn(p) })
            pageStack.pop(returnTo)
        }
    }
}
