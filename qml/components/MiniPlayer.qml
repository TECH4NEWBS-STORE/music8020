import QtQuick 2.0
import Sailfish.Silica 1.0
import "../api"
import "../player"

// Now-playing strip shown at the bottom of every list. Tap (or press 0) to open the player.
BackgroundItem {
    id: mini
    visible: Player.current !== null
    height: visible ? Theme.itemSizeSmall : 0
    width: parent ? parent.width : 0
    signal open()
    onClicked: open()

    Rectangle {
        anchors.fill: parent
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.15)
    }
    Rectangle {
        // progress line
        anchors.top: parent.top
        height: Theme.paddingSmall / 2 + 1
        width: Player.duration > 0 ? parent.width * Player.position / Player.duration : 0
        color: Theme.highlightColor
    }
    Image {
        id: art
        x: Theme.horizontalPageMargin
        anchors.verticalCenter: parent.verticalCenter
        width: parent.height - Theme.paddingMedium * 2
        height: width
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: width
        sourceSize.height: height
        source: Player.current && Player.current.coverArt ? Api.coverUrl(Player.current.coverArt, 96) : ""
    }
    Column {
        anchors {
            left: art.right; leftMargin: Theme.paddingMedium
            right: stateLabel.left; rightMargin: Theme.paddingMedium
            verticalCenter: parent.verticalCenter
        }
        Label {
            width: parent.width
            text: Player.current ? Player.current.title : ""
            font.pixelSize: Theme.fontSizeSmall
            truncationMode: TruncationMode.Fade
            color: Theme.highlightColor
        }
        Label {
            width: parent.width
            text: Player.current ? Player.current.artist : ""
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
            color: Theme.secondaryHighlightColor
        }
    }
    PlayStateIcon {
        id: stateLabel
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
        playing: Player.playing
        opacity: Player.buffering ? 0.4 : 1
    }
}
