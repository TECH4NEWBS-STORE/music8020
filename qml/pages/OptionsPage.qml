import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Keypad menu for one row (opened with the Options / Menu key, by holding OK, or a long tap).
ListPage {
    id: page
    property var options: []
    property var owner: null       // the ListPage that asked; runs the choice once it's back on top
    property var handler: null
    showThumbs: true
    t9Enabled: false

    Component.onCompleted: {
        for (var i = 0; i < options.length; i++)
            addRow({ kind: "action", itemId: options[i].id, title: options[i].title, icon: options[i].icon || "" })
        list.currentIndex = 0
    }
    onActivated: {
        var h = handler, o = owner, id = item.itemId
        pageStack.pop()
        if (h && o) o.runWhenActive(function () { h(id) })
    }
}
