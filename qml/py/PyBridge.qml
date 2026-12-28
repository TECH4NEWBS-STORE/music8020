import QtQuick 2.0
import io.thp.pyotherside 1.3
import "."

// Loaded through a Loader in Py.qml so a missing PyOtherSide never breaks the app.
Python {
    id: py

    function run(name, args, cb) { call("music8020.run", [name, args || []], cb) }

    Component.onCompleted: {
        var names = ["progress", "trackError", "jobDone", "scanProgress", "scanDone",
                     "songReady", "songProgress"]
        for (var i = 0; i < names.length; i++) {
            (function (n) {
                setHandler(n, function () { Py.event(n, Array.prototype.slice.call(arguments)) })
            })(names[i])
        }
        addImportPath(Qt.resolvedUrl("../../python"))
        importModule("music8020", function () { Py._ready() })
    }
    onError: Py._pyError(traceback)
}
