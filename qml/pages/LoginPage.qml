import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../api"

// Server login for Subsonic or Jellyfin.
Page {
    id: page
    allowedOrientations: Orientation.Portrait
    property string kind: "subsonic"      // subsonic | jellyfin
    property var returnTo: null
    property string statusText: ""
    property bool busy: false
    readonly property bool jf: kind === "jellyfin"
    property alias urlText: urlField.text
    property alias userText: userField.text
    property alias passText: passField.text

    property bool _focused: false
    onStatusChanged: {
        if (status === PageStatus.Active && !_focused) {
            _focused = true
            if (urlField.text.length === 0) urlField.forceActiveFocus()
            else if (userField.text.length === 0) userField.forceActiveFocus()
            else passField.forceActiveFocus()
        }
    }

    function goBack() { if (!backTimer.running) backTimer.start() }
    Timer {
        id: backTimer
        interval: 200
        onTriggered: if (page.status === PageStatus.Active && !pageStack.busy && pageStack.currentPage === page) pageStack.pop()
    }
    Keys.onReleased: {
        if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Back) && !event.isAutoRepeat) { event.accepted = true; goBack() }
    }

    function ensureVisible(item) {
        var p = item.mapToItem(flick.contentItem, 0, 0)
        if (p.y < flick.contentY) flick.contentY = Math.max(0, p.y - Theme.paddingLarge)
        else if (p.y + item.height > flick.contentY + flick.height)
            flick.contentY = Math.min(flick.contentHeight - flick.height, p.y + item.height - flick.height + Theme.paddingLarge)
    }

    function login() {
        if (busy) return
        var url = urlField.text.trim(), user = userField.text.trim()
        if (!url || !user) { statusText = qsTr("Enter the server address and username"); return }
        busy = true
        statusText = qsTr("Logging in…")
        var ok = function () {
            page.busy = false
            Api.setMode(page.kind)
            page.statusText = qsTr("Connected")
            var home = pageStack.find(function (p) { return p.isHome === true })
            if (home) pageStack.pop(home)
        }
        var fail = function (e) { page.busy = false; page.statusText = qsTr("Failed: %1").arg(e) }
        if (jf) Api.jellyfinLogin(url, user, passField.text, ok, fail)
        else Api.subsonicLogin(url, user, passField.text, ok, fail)
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge
        VerticalScrollDecorator {}

        Column {
            id: col
            width: parent.width

            CompactHeader {
                title: page.jf ? qsTr("Jellyfin login") : qsTr("Subsonic login")
                description: qsTr("Up/Down move · OK on “Log in”")
            }
            TextField {
                id: urlField
                width: parent.width
                label: qsTr("Server address")
                placeholderText: page.jf ? "https://jellyfin.example.com" : "https://music.example.com"
                text: page.jf ? Api.jfUrl : Api.serverUrl
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: userField.forceActiveFocus()
                Keys.onDownPressed: userField.forceActiveFocus()
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(urlField)
            }
            TextField {
                id: userField
                width: parent.width
                label: qsTr("Username")
                placeholderText: label
                text: page.jf ? Api.jfUser : Api.username
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: passField.forceActiveFocus()
                Keys.onUpPressed: urlField.forceActiveFocus()
                Keys.onDownPressed: passField.forceActiveFocus()
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(userField)
            }
            PasswordField {
                id: passField
                width: parent.width
                label: qsTr("Password")
                text: page.jf ? "" : Api.password
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.login()
                Keys.onUpPressed: userField.forceActiveFocus()
                Keys.onDownPressed: loginBtn.forceActiveFocus()
                Keys.onReturnPressed: page.login()
                Keys.onEnterPressed: page.login()
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(passField)
            }
            KeyButton {
                id: loginBtn
                text: qsTr("Log in")
                value: page.busy ? "…" : ""
                description: page.statusText
                onActivated: page.login()
                KeyNavigation.up: passField
                onActiveFocusChanged: if (activeFocus) page.ensureVisible(loginBtn)
            }
            Item { width: 1; height: Theme.paddingLarge }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: page.jf ? qsTr("The address is what you open in a browser, e.g. http://192.168.1.10:8096. Music8020 keeps a login token, not your password.")
                              : qsTr("Works with Navidrome, Airsonic, Gonic, Ampache and other Subsonic-API servers. If login fails on an LDAP server, switch Settings → Login method to “Plain password”.")
            }
        }
    }
}
