import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"
import "../player"

Page {
    id: page
    readonly property bool isNowPlaying: true
    allowedOrientations: Orientation.Portrait
    focus: true

    property bool _seeking: false
    property bool _swallowRelease: false
    property string flash: ""

    onStatusChanged: if (status === PageStatus.Active) keyCatcher.forceActiveFocus()

    // Deferred back: lets Sailfish's own back key win if it already handled the press.
    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: if (page.status === PageStatus.Active && !pageStack.busy && pageStack.currentPage === page) pageStack.pop()
    }

    function showFlash(t) { flash = t; flashTimer.restart() }
    Timer { id: flashTimer; interval: 900; onTriggered: page.flash = "" }

    function openQueue() { pageStack.push(Qt.resolvedUrl("QueuePage.qml")) }

    // All key handling lives on this invisible item, which always holds focus.
    // (Nothing else on the page can take focus, so OK can't "click" a button by accident.)
    Item {
        id: keyCatcher
        focus: true

    Keys.onPressed: {
        var k = event.key
        event.accepted = true
        if (showHelp) { if (!event.isAutoRepeat) { showHelp = false; _swallowRelease = true } return }
        if (k === Qt.Key_Right || k === Qt.Key_Left) {
            if (event.isAutoRepeat) {
                _seeking = true
                Player.seekBy(k === Qt.Key_Right ? 3000 : -3000)
                showFlash(Api.fmtTime(Player.position / 1000))
            }
        }
        else if (event.isAutoRepeat) { return }
        else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Select
                 || k === Qt.Key_Space || k === Qt.Key_5 || k === Qt.Key_MediaTogglePlayPause
                 || k === Qt.Key_MediaPlay || k === Qt.Key_MediaPause) Player.toggle()
        else if (k === Qt.Key_MediaNext) Player.next()
        else if (k === Qt.Key_MediaPrevious) Player.previous()
        else if (k === Qt.Key_NumberSign || k === Qt.Key_Asterisk) showHelp = true
        else if (k === Qt.Key_Up || k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace) { /* on release */ }
        else if (k === Qt.Key_Down || k === Qt.Key_2) openQueue()
        else if (k === Qt.Key_4) { Player.seekBy(-15000); showFlash("−15s") }
        else if (k === Qt.Key_6) { Player.seekBy(15000); showFlash("+15s") }
        else if (k === Qt.Key_1) { Player.toggleShuffle(); showFlash(Player.shuffle ? qsTr("Shuffle on") : qsTr("Shuffle off")) }
        else if (k === Qt.Key_3) { Player.cycleRepeat(); showFlash([qsTr("Repeat off"), qsTr("Repeat all"), qsTr("Repeat one")][Player.repeatMode]) }
        else if (k === Qt.Key_8 && Player.current && Player.current.albumId)
            pageStack.push(Qt.resolvedUrl("TracksPage.qml"), { source: "album", sourceId: Player.current.albumId })
        else if (k === Qt.Key_9 && Player.current && Player.current.artistId)
            pageStack.push(Qt.resolvedUrl("ArtistPage.qml"), { artistId: Player.current.artistId, artistName: Player.current.artist })
        else event.accepted = false
    }
    Keys.onReleased: {
        var k = event.key
        if (_swallowRelease) { if (!event.isAutoRepeat) _swallowRelease = false; event.accepted = true; return }
        if ((k === Qt.Key_Right || k === Qt.Key_Left) && !event.isAutoRepeat) {
            if (!_seeking) { if (k === Qt.Key_Right) Player.next(); else Player.previous() }
            _seeking = false
            event.accepted = true
        } else if ((k === Qt.Key_Up || k === Qt.Key_Escape || k === Qt.Key_Back || k === Qt.Key_Backspace)
                   && !event.isAutoRepeat) {
            event.accepted = true
            page.goBack()
        }
    }
    }

    // Same sizing as Pod8020: the cover takes all the room the text and controls leave,
    // and the whole block is centred in the space above the key hint.
    readonly property real otherHeight: titleLbl.height + subLbl.height + progressItem.height + controls.height
                                        + col.spacing * 4
    readonly property real coverSize: Math.max(Theme.itemSizeLarge,
                                               Math.min(width - Theme.horizontalPageMargin * 2,
                                                        height - hint.height - otherHeight - Theme.paddingLarge * 2))
    property bool showHelp: false

    Column {
        id: col
        width: parent.width
        spacing: Theme.paddingMedium
        y: Math.max(Theme.paddingMedium, (page.height - hint.height - Theme.paddingMedium - height) / 2)

        Item {
            width: parent.width
            height: page.coverSize
            Rectangle {
                anchors.centerIn: parent
                width: page.coverSize; height: width
                color: Theme.rgba(Theme.primaryColor, 0.08)
                Image {
                    anchors.centerIn: parent
                    source: "image://theme/icon-l-music?" + Theme.secondaryColor
                    visible: art.status !== Image.Ready
                }
            }
            Image {
                id: art
                anchors.centerIn: parent
                width: page.coverSize; height: width
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize.width: width
                sourceSize.height: height
                source: Player.current && Player.current.coverArt ? Api.coverUrl(Player.current.coverArt, 500) : ""
            }
            Rectangle {
                anchors.centerIn: parent
                visible: page.flash.length > 0
                width: flashLabel.width + Theme.paddingLarge * 2
                height: flashLabel.height + Theme.paddingMedium * 2
                radius: Theme.paddingSmall
                color: Theme.rgba(Theme.highlightDimmerColor, 0.9)
                Label { id: flashLabel; anchors.centerIn: parent; text: page.flash; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeLarge }
            }
            BusyIndicator {
                anchors.centerIn: parent
                size: BusyIndicatorSize.Medium
                running: Player.buffering
            }
            Label {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.paddingLarge }
                visible: Player.waiting && Player.loadPercent > 0
                text: qsTr("Loading %1%").arg(Player.loadPercent)
                font.pixelSize: Theme.fontSizeSmall
                Rectangle { anchors.fill: parent; anchors.margins: -Theme.paddingSmall; z: -1; color: Theme.rgba("black", 0.6) }
            }
        }

        Label {
            id: titleLbl
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            text: Player.current ? Player.current.title : qsTr("Nothing playing")
            font.pixelSize: Theme.fontSizeMedium
            color: Theme.highlightColor
            horizontalAlignment: Text.AlignHCenter
            truncationMode: TruncationMode.Fade
        }
        Label {
            id: subLbl
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            text: Player.current ? Player.current.artist + (Player.current.album ? " — " + Player.current.album : "") : ""
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryHighlightColor
            horizontalAlignment: Text.AlignHCenter
            truncationMode: TruncationMode.Fade
        }

        // Progress (tap to seek)
        Item {
            id: progressItem
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            height: Theme.itemSizeExtraSmall
            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -Theme.paddingMedium
                width: parent.width; height: Theme.paddingSmall
                radius: height / 2
                color: Theme.rgba(Theme.primaryColor, 0.2)
                Rectangle {
                    height: parent.height; radius: parent.radius
                    width: Player.duration > 0 ? parent.width * Math.min(1, Player.position / Player.duration) : 0
                    color: Theme.highlightColor
                }
            }
            Label {
                anchors { left: parent.left; top: track.bottom; topMargin: Theme.paddingSmall }
                text: Api.fmtTime(Player.position / 1000)
                font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor
            }
            Label {
                anchors { horizontalCenter: parent.horizontalCenter; top: track.bottom; topMargin: Theme.paddingSmall }
                text: Player.queue.length > 0 ? (Player.index + 1) + " / " + Player.queue.length + (Player.isLocal ? qsTr(" · on phone") : "") : ""
                font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor
            }
            Label {
                anchors { right: parent.right; top: track.bottom; topMargin: Theme.paddingSmall }
                text: Api.fmtTime(Player.duration / 1000)
                font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor
            }
            MouseArea {
                anchors.fill: parent
                onClicked: if (Player.duration > 0) Player.seek(Player.duration * mouse.x / width)
            }
        }

        Row {
            id: controls
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.paddingMedium
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                iconSource: "image://theme/icon-m-shuffle"
                active: Player.shuffle
                onClicked: { Player.toggleShuffle(); keyCatcher.forceActiveFocus() }
            }
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                iconSource: "image://theme/icon-m-previous"
                onClicked: { Player.previous(); keyCatcher.forceActiveFocus() }
            }
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                large: true
                iconSource: Player.playing ? "image://theme/icon-l-pause" : "image://theme/icon-l-play"
                onClicked: { Player.toggle(); keyCatcher.forceActiveFocus() }
            }
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                iconSource: "image://theme/icon-m-next"
                onClicked: { Player.next(); keyCatcher.forceActiveFocus() }
            }
            ControlButton {
                anchors.verticalCenter: parent.verticalCenter
                iconSource: Player.repeatMode === 2 ? "image://theme/icon-m-repeat-single" : "image://theme/icon-m-repeat"
                active: Player.repeatMode > 0
                onClicked: { Player.cycleRepeat(); keyCatcher.forceActiveFocus() }
            }
        }

    }

    Label {
        anchors { top: col.top; horizontalCenter: parent.horizontalCenter }
        width: page.coverSize
        visible: Player.lastError.length > 0
        text: qsTr("Playback error: %1").arg(Player.lastError)
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.errorColor
        horizontalAlignment: Text.AlignHCenter
        Rectangle { anchors.fill: parent; anchors.margins: -Theme.paddingSmall; z: -1; color: Theme.rgba("black", 0.75) }
    }

    Label {
        id: hint
        anchors { bottom: parent.bottom; bottomMargin: Theme.paddingMedium; horizontalCenter: parent.horizontalCenter }
        width: parent.width - 2 * Theme.horizontalPageMargin
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeTiny
        color: Theme.secondaryColor
        text: qsTr("# all keys · Down queue · Up back")
    }

    // Full key help, toggled with # (any key closes it)
    Rectangle {
        anchors.fill: parent
        visible: page.showHelp
        color: Theme.rgba("black", 0.88)
        MouseArea { anchors.fill: parent; onClicked: page.showHelp = false }
        Column {
            anchors.centerIn: parent
            width: parent.width - 2 * Theme.horizontalPageMargin
            spacing: Theme.paddingSmall
            Label { text: qsTr("Player keys"); color: Theme.highlightColor; font.pixelSize: Theme.fontSizeLarge }
            Repeater {
                model: [
                    [qsTr("OK / 5"), qsTr("Play / pause")],
                    [qsTr("Left / Right"), qsTr("Previous / next track")],
                    [qsTr("Hold Left/Right"), qsTr("Rewind / fast-forward")],
                    [qsTr("4 / 6"), qsTr("Back / forward 15 s")],
                    [qsTr("Up"), qsTr("Back to browsing")],
                    [qsTr("Down / 2"), qsTr("Show queue")],
                    [qsTr("1"), qsTr("Shuffle on/off")],
                    [qsTr("3"), qsTr("Repeat off / all / one")],
                    [qsTr("8"), qsTr("Go to album")],
                    [qsTr("9"), qsTr("Go to artist")]
                ]
                delegate: Row {
                    width: parent.width
                    spacing: Theme.paddingMedium
                    Label { id: keyLbl; width: parent.width * 0.36; text: modelData[0]; color: Theme.highlightColor
                            font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.Wrap }
                    Label { width: parent.width - keyLbl.width - parent.spacing; text: modelData[1]
                            font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.Wrap }
                }
            }
        }
    }
}
