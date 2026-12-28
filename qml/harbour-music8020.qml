import QtQuick 2.0
import Sailfish.Silica 1.0
import "components"
import "pages"
import "api"
import "player"
import "downloads"

ApplicationWindow {
    id: app
    initialPage: Component { HomePage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: Orientation.Portrait

    Component.onCompleted: {
        Api.load()
        Player.localPathFor = function (id) { return Downloads.localPath(id) }
    }

    // A queue from another source can't play any more.
    Connections {
        target: Api
        onSourceChanged: Player.clear()
    }

    // Optional system media integration; silently skipped if unavailable.
    Loader { source: "components/MprisBridge.qml"; asynchronous: true }
    Loader { source: "components/KeepAwake.qml"; asynchronous: true }
}
