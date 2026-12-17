import QtQuick 2.0
import Sailfish.Silica 1.0
import "../api"
import "../player"

// One row in a FocusList. Model roles used (all strings):
// title, subtitle, meta, coverArt, icon, kind, saved (bool: song is downloaded)
ListItem {
    id: row

    property bool showThumb: true
    readonly property bool isCurrent: ListView.isCurrentItem
    readonly property bool isAction: model.kind === "action"
    readonly property bool isPlaying: model.kind === "song" && Player.current
                                      && Player.current.id === model.itemId && model.itemId !== ""

    width: ListView.view ? ListView.view.width : 0
    contentHeight: Theme.itemSizeSmall

    onClicked: {
        ListView.view.currentIndex = index
        ListView.view.forceActiveFocus()
        ListView.view.activated(index)
    }
    onPressAndHold: {
        ListView.view.currentIndex = index
        ListView.view.forceActiveFocus()
        ListView.view.optionsRequested(index)
    }

    // Strong left accent so the focused row is obvious at a glance.
    Rectangle {
        width: Theme.paddingSmall
        height: parent.height
        color: Theme.highlightColor
        visible: row.isCurrent
    }

    Item {
        id: thumb
        visible: row.showThumb
        x: Theme.paddingLarge
        width: visible ? Theme.itemSizeSmall - Theme.paddingSmall * 2 : 0
        height: width
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.fill: parent
            color: Theme.rgba(Theme.primaryColor, 0.08)
            visible: cover.status !== Image.Ready
        }
        Image {
            id: icon
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            source: model.icon ? model.icon + "?" + (row.isCurrent ? Theme.highlightColor : Theme.primaryColor)
                               : "image://theme/icon-m-music?" + Theme.secondaryColor
            sourceSize.width: Theme.iconSizeMedium
            sourceSize.height: Theme.iconSizeMedium
        }
        Image {
            id: cover
            anchors.fill: parent
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: width
            sourceSize.height: height
            source: model.coverArt ? Api.coverUrl(model.coverArt, 128) : ""
        }
    }

    Column {
        anchors {
            left: thumb.right
            leftMargin: row.showThumb ? Theme.paddingMedium : 0
            right: metaLabel.left
            rightMargin: Theme.paddingSmall
            verticalCenter: parent.verticalCenter
        }
        Label {
            width: parent.width
            text: model.title
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeMedium
            font.bold: row.isCurrent || row.isAction
            color: (row.isCurrent || row.highlighted || row.isPlaying) ? Theme.highlightColor : Theme.primaryColor
        }
        Label {
            width: parent.width
            text: model.subtitle
            visible: text.length > 0
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeExtraSmall
            color: (row.isCurrent || row.highlighted) ? Theme.secondaryHighlightColor : Theme.secondaryColor
        }
    }

    PlayStateIcon {
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
        visible: row.isPlaying
        playing: Player.playing
    }
    // "On the phone" dot next to the duration
    Rectangle {
        anchors { right: metaLabel.left; rightMargin: Theme.paddingSmall; verticalCenter: parent.verticalCenter }
        visible: model.saved === true && !row.isPlaying
        width: Theme.paddingSmall + 2; height: width; radius: width / 2
        color: Theme.highlightColor
    }
    Label {
        id: metaLabel
        anchors {
            right: parent.right
            rightMargin: Theme.horizontalPageMargin
            verticalCenter: parent.verticalCenter
        }
        text: row.isPlaying ? "    " : model.meta
        font.pixelSize: Theme.fontSizeExtraSmall
        color: row.isPlaying ? Theme.highlightColor : Theme.secondaryColor
    }
}
