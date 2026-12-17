pragma Singleton
import QtQuick 2.0

// The app's one Python interpreter (PyOtherSide): downloads and the local music library.
// Other singletons talk to it through call() and the event signal, never the other way
// round, so there is no import cycle (Qt 5.6 deadlocks on those).
Item {
    id: py

    property bool ready: false
    readonly property bool failed: bridge.status === Loader.Error
    readonly property string problem: failed
        ? qsTr("Needs PyOtherSide. Install it with: devel-su pkcon install pyotherside-qml-plugin-python3-qt5")
        : ""
    property var _pending: []

    signal event(string name, var args)

    Loader {
        id: bridge
        source: "PyBridge.qml"
        onStatusChanged: if (status === Loader.Error) py._flushFailed()
    }

    function _ready() {
        ready = true
        var p = _pending
        _pending = []
        for (var i = 0; i < p.length; i++) _send(p[i])
    }
    function _pyError(tb) { console.log("python error: " + tb) }
    function _flushFailed() {
        var p = _pending
        _pending = []
        for (var i = 0; i < p.length; i++) if (p[i].fail) p[i].fail(problem)
    }

    // call("artists", [], function (result) {...}, function (message) {...})
    function call(name, args, ok, fail) {
        var c = { name: name, args: args || [], ok: ok, fail: fail }
        if (failed) { if (fail) fail(problem); return }
        if (!ready) { _pending.push(c); return }
        _send(c)
    }
    function _send(c) {
        bridge.item.run(c.name, c.args, function (r) {
            if (r && r.ok) { if (c.ok) c.ok(r.result) }
            else if (c.fail) c.fail(r ? r.error : qsTr("Python error"))
        })
    }
}
