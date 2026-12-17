import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"

// Where does the music come from? Shown on first launch and from Settings → Music source.
ListPage {
    id: page
    property bool firstRun: false
    title: firstRun ? "Music8020" : qsTr("Music source")
    description: firstRun ? qsTr("Welcome! Where is your music?") : qsTr("Now: %1").arg(Api.modeName())
    t9Enabled: false

    Component.onCompleted: {
        addRow({ kind: "action", itemId: "local", title: qsTr("Music on this phone"),
                 subtitle: qsTr("Pick a folder on the phone or SD card · offline"), icon: "image://theme/icon-m-sd-card",
                 meta: Api.mode === "local" ? qsTr("now") : "" })
        addRow({ kind: "action", itemId: "subsonic", title: qsTr("Subsonic server"),
                 subtitle: qsTr("Navidrome, Airsonic, Gonic… · stream & download"), icon: "image://theme/icon-m-cloud-download",
                 meta: Api.mode === "subsonic" ? qsTr("now") : "" })
        addRow({ kind: "action", itemId: "jellyfin", title: qsTr("Jellyfin server"),
                 subtitle: qsTr("Stream & download from Jellyfin"), icon: "image://theme/icon-m-cloud-download",
                 meta: Api.mode === "jellyfin" ? qsTr("now") : "" })
        list.currentIndex = Api.mode === "subsonic" ? 1 : Api.mode === "jellyfin" ? 2 : 0
    }

    function finish() {
        var home = pageStack.find(function (p) { return p.isHome === true })
        if (home) pageStack.pop(home)
    }

    onActivated: {
        if (item.itemId === "local") {
            // Already set up with folders? Switch straight back; otherwise pick one.
            if (Api.localFolders.length > 0 && Api.mode !== "local") { Api.setMode("local"); finish(); return }
            pageStack.push(Qt.resolvedUrl("FolderPickerPage.qml"), {
                returnTo: page,
                picked: function (path) {
                    Api.localFolders = [path]
                    Api.setMode("local")
                    page.finish()
                }
            })
        } else {
            pageStack.push(Qt.resolvedUrl("LoginPage.qml"), { kind: item.itemId, returnTo: page })
        }
    }
}
