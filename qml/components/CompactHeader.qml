import QtQuick 2.0
import Sailfish.Silica 1.0

// Short header: the 640px-tall screen can't spare a full Silica PageHeader.
Item {
    id: header
    property alias title: titleLabel.text
    property alias description: descLabel.text
    property bool busy: false
    property bool showOptions: false     // "Options" soft-key label, top right like the phone's own apps
    signal optionsClicked()

    width: parent ? parent.width : 0
    height: Theme.itemSizeSmall + (descLabel.text.length > 0 ? descLabel.height : 0)

    Label {
        id: titleLabel
        anchors {
            left: parent.left; leftMargin: Theme.horizontalPageMargin
            right: optLabel.visible ? optLabel.left : busyInd.left; rightMargin: Theme.paddingMedium
            top: parent.top; topMargin: Theme.paddingMedium
        }
        font.pixelSize: Theme.fontSizeLarge
        font.family: Theme.fontFamilyHeading
        color: Theme.highlightColor
        truncationMode: TruncationMode.Fade
    }
    Label {
        id: descLabel
        anchors {
            left: titleLabel.left; right: parent.right; rightMargin: Theme.horizontalPageMargin
            top: titleLabel.bottom
        }
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryHighlightColor
        truncationMode: TruncationMode.Fade
    }
    Label {
        id: optLabel
        visible: header.showOptions && !header.busy
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; top: parent.top; topMargin: Theme.paddingSmall }
        text: qsTr("Options")
        font.pixelSize: Theme.fontSizeExtraSmall
        color: optMouse.pressed ? Theme.highlightColor : Theme.secondaryHighlightColor
        MouseArea { id: optMouse; anchors.fill: parent; anchors.margins: -Theme.paddingMedium; onClicked: header.optionsClicked() }
    }
    BusyIndicator {
        id: busyInd
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: titleLabel.verticalCenter }
        size: BusyIndicatorSize.ExtraSmall
        running: header.busy
        width: running ? implicitWidth : 0
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width; height: 1
        color: Theme.rgba(Theme.highlightColor, 0.3)
    }
}
