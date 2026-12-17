import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../downloads"

Page {
    id: page
    allowedOrientations: Orientation.Portrait

    property int bitRateIdx: Math.max(0, Api.bitRates.indexOf(Api.maxBitRate))
    property int dlBitRateIdx: Math.max(0, Api.bitRates.indexOf(Api.downloadBitRate))

    onStatusChanged: if (status === PageStatus.Active && !col.hasFocus()) sourceBtn.forceActiveFocus()

    // Keep the focused control on screen when moving with the D-pad.
    function ensureVisible(item) {
        var p = item.mapToItem(flick.contentItem, 0, 0)
        if (p.y < flick.contentY) flick.contentY = Math.max(0, p.y - Theme.paddingLarge)
        else if (p.y + item.height > flick.contentY + flick.height)
            flick.contentY = Math.min(flick.contentHeight - flick.height, p.y + item.height - flick.height + Theme.paddingLarge)
    }

    function bitRateText(i) { return Api.bitRates[i] === 0 ? qsTr("Original") : Api.bitRates[i] + " kbps" }

    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: if (page.status === PageStatus.Active && !pageStack.busy && pageStack.currentPage === page) pageStack.pop()
    }
    Keys.onReleased: {
        if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Back || event.key === Qt.Key_Backspace) && !event.isAutoRepeat) {
            event.accepted = true; goBack()
        }
    }

    function locIndex() {
        var l = Downloads.locations
        for (var i = 0; i < l.length; i++) if (l[i].id === Api.downloadLocation) return i
        return -1
    }
    function stepLocation(d) {
        var l = Downloads.locations
        if (l.length === 0) return
        var i = locIndex()
        i = i < 0 ? 0 : (i + d + l.length) % l.length
        Api.downloadLocation = l[i].id
        Api.save()
    }
    function stepQuality(d) {
        bitRateIdx = (bitRateIdx + d + Api.bitRates.length) % Api.bitRates.length
        Api.maxBitRate = Api.bitRates[bitRateIdx]
        Api.save()
    }
    function stepDlQuality(d) {
        dlBitRateIdx = (dlBitRateIdx + d + Api.bitRates.length) % Api.bitRates.length
        Api.downloadBitRate = Api.bitRates[dlBitRateIdx]
        Api.save()
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        VerticalScrollDecorator {}

        Column {
            id: col
            width: parent.width
            function hasFocus() {
                for (var i = 0; i < children.length; i++) if (children[i].activeFocus) return true
                return false
            }

            CompactHeader { title: qsTr("Settings"); description: qsTr("Up/Down move · OK select · Left/Right change") }

            KeyButton {
                id: sourceBtn
                text: qsTr("Music source")
                value: Api.mode === "local" ? qsTr("Phone") : Api.mode === "subsonic" ? "Subsonic"
                     : Api.mode === "jellyfin" ? "Jellyfin" : qsTr("None")
                description: Api.configured ? Api.accountText() + "\n" + qsTr("OK to switch: phone / SD card, Subsonic or Jellyfin")
                                            : qsTr("OK to choose: phone / SD card, Subsonic or Jellyfin")
                onActivated: pageStack.push(Qt.resolvedUrl("SetupPage.qml"))
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(sourceBtn)
            }
            KeyButton {
                id: accountBtn
                visible: Api.isServer
                text: qsTr("Server login")
                description: (Api.serverInfo ? Api.serverInfo + " · " : "") + qsTr("Change the server or log in again")
                onActivated: pageStack.push(Qt.resolvedUrl("LoginPage.qml"), { kind: Api.mode })
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(accountBtn)
            }
            KeyButton {
                id: foldersBtn
                visible: Api.mode === "local"
                text: qsTr("Music folders")
                value: String(Api.localFolders.length)
                description: Api.scanning ? qsTr("Scanning… %1 songs").arg(Api.scanCount)
                                          : qsTr("%1 songs · add an SD card folder or rescan").arg(Api.scanCount)
                onActivated: pageStack.push(Qt.resolvedUrl("FoldersPage.qml"))
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(foldersBtn)
            }
            KeyButton {
                id: qualityBtn
                visible: Api.isServer
                text: qsTr("Stream quality")
                value: "‹ " + page.bitRateText(page.bitRateIdx) + " ›"
                description: qsTr("Lower saves mobile data (server converts to MP3)")
                onActivated: page.stepQuality(1)
                onStepRight: page.stepQuality(1)
                onStepLeft: page.stepQuality(-1)
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(qualityBtn)
            }
            KeyButton {
                id: dlLocBtn
                visible: Api.canDownload
                text: qsTr("Save downloads to")
                value: "‹ " + Downloads.locationLabel(Api.downloadLocation) + " ›"
                description: !Downloads.available ? (Downloads.problem || qsTr("Starting…"))
                             : Downloads.locationPath(Api.downloadLocation)
                               + (Downloads.locations.length < 2 ? "\n" + qsTr("No SD card found. Insert one and reopen Settings.") : "")
                onActivated: page.stepLocation(1)
                onStepRight: page.stepLocation(1)
                onStepLeft: page.stepLocation(-1)
                onActiveFocusChanged: if (activeFocus) { Downloads.refreshLocations(); page.ensureVisible(dlLocBtn) }
            }
            KeyButton {
                id: dlQualityBtn
                visible: Api.canDownload
                text: qsTr("Download as")
                value: "‹ " + page.bitRateText(page.dlBitRateIdx) + " ›"
                description: page.dlBitRateIdx === 0 ? qsTr("Original files (largest, best quality)")
                                                     : qsTr("Converted to MP3 by the server (smaller)")
                onActivated: page.stepDlQuality(1)
                onStepRight: page.stepDlQuality(1)
                onStepLeft: page.stepDlQuality(-1)
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(dlQualityBtn)
            }
            KeyButton {
                id: authBtn
                visible: Api.mode === "subsonic"
                text: qsTr("Login method")
                value: Api.legacyAuth ? qsTr("Plain password") : qsTr("Token")
                description: qsTr("Use “Plain password” only if Token login fails (e.g. LDAP-backed servers)")
                onActivated: { Api.legacyAuth = !Api.legacyAuth; Api.save() }
                onStepLeft: activated()
                onStepRight: activated()
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(authBtn)
            }
            KeyButton {
                id: keyTestBtn
                text: qsTr("Key tester")
                description: qsTr("Shows what each phone key sends — handy if a key doesn't work")
                onActivated: pageStack.push(Qt.resolvedUrl("KeyTestPage.qml"))
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(keyTestBtn)
            }
            KeyButton {
                id: doneBtn
                text: qsTr("Done")
                onActivated: page.goBack()
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(doneBtn)
            }

            Item { width: 1; height: Theme.paddingLarge }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Music8020 %1 · music on the phone, Subsonic or Jellyfin.").arg(Api.clientVersion) + "\n\n"
                      + qsTr("In lists: Up/Down move · OK or Right opens · Left goes back · 2–9 jump to a letter · * and # page up/down · 1 jumps to top · 0 opens Now Playing") + "\n\n"
                      + qsTr("Options (download a song, album or whole artist, play next, go to artist…): press the Options / Menu key, hold OK, or long-tap a row. A dot next to a song means it is saved on the phone.")
            }
        }
    }
}
