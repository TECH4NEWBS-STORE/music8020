import QtQuick 2.0
import QtTest 1.0
import "app/api"
import "app/player"
import "app/downloads"

// End-to-end flow on Qt 5.6 with Silica stubs:
// first run → local folder (picker) → Jellyfin (local test server) → Subsonic (demo.navidrome.org).
Item {
    id: root
    width: 480; height: 640

    // Stands in for Sailfish: counts Back events the app left alone.
    property int sysBack: 0
    Keys.onPressed: if (event.key === Qt.Key_Back) sysBack++
    Keys.onReleased: if (event.key === Qt.Key_Back) sysBack++

    Loader { id: appLoader; anchors.fill: parent; active: false; source: "app/harbour-music8020.qml" }
    Loader { id: coverLoader; active: false; width: 234; height: 374; source: "app/cover/CoverPage.qml" }

    TestCase {
        id: tc
        name: "flow"
        when: windowShown

        property int shot: 0
        property int failures: 0
        function snap(name) {
            wait(400)
            var done = false
            root.grabToImage(function (r) { r.saveToFile("/out/" + (++tc.shot < 10 ? "0" : "") + tc.shot + "-" + name + ".png"); done = true })
            waitFor(function () { return done }, 5000)
        }
        function waitFor(fn, ms) {
            var t = 0
            while (!fn() && t < ms) { wait(100); t += 100 }
            return fn()
        }
        function ps() { return appLoader.item.pageStack }
        function cur() { return ps().currentPage }
        function name() { var c = cur(); return c.title || (c.isNowPlaying ? "NowPlaying" : "?") }
        function log(msg) { console.warn("### " + msg + " | depth=" + ps().depth + " page=" + name()) }
        function check(cond, msg) { console.warn((cond ? "### PASS " : "### FAIL ") + msg); if (!cond) failures++ }
        function settle() { wait(300); waitFor(function () { return !ps().busy }, 2000); wait(350) }
        function waitLoaded() { waitFor(function () { return cur().loading === undefined || cur().loading === false }, 90000); wait(300) }
        function ok() { keyClick(Qt.Key_Return); settle() }
        function goHome() { var n = 0; while (ps().depth > 1 && n++ < 12) { keyClick(cur().isNowPlaying ? Qt.Key_Up : Qt.Key_Left); settle() } }
        function rowIndex(pred) {
            var c = cur()
            for (var i = 0; i < c.items.count; i++) if (pred(c.items.get(i))) return i
            return -1
        }
        function select(pred) {
            var i = rowIndex(pred)
            if (i >= 0) cur().list.currentIndex = i
            return i
        }
        function selectId(id) { return select(function (r) { return r.itemId === id }) }
        function homeSelect(id) {
            goHome()
            var i = selectId(id)
            log("homeSelect " + id + " idx=" + i)
            ok()
        }
        function rowTitles() {
            var c = cur(), out = []
            for (var i = 0; i < c.items.count; i++) out.push(c.items.get(i).title)
            return out.join(" | ")
        }
        function optionIds() {
            var c = cur(), out = []
            for (var i = 0; i < c.items.count; i++) out.push(c.items.get(i).itemId)
            return out
        }
        // Pick an option in the open OptionsPage and wait for the owner to run it.
        function chooseOption(id) {
            check(cur().options !== undefined, "options menu open (" + optionIds().join(",") + ")")
            check(selectId(id) >= 0, "option '" + id + "' offered")
            ok(); wait(400); settle()
        }
        function nLocal() { var n = 0; for (var k in Downloads.local) n++; return n }
        function lastJobDone() {
            return waitFor(function () { var j = Downloads.jobs; return j.length > 0 && j[j.length - 1].finished }, 240000)
        }
        function login(url, user, pass) {
            waitFor(function () { return cur().urlText !== undefined }, 3000)
            log("login page")
            cur().urlText = url; cur().userText = user; cur().passText = pass
            // keypad: URL → user → password → "Log in"
            keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return)
            waitFor(function () { return cur().isHome === true }, 20000); settle()
            if (cur().statusText !== undefined) log("login stuck: " + cur().statusText)
        }

        function type(s) { for (var i = 0; i < s.length; i++) keyClick(s.charAt(i)) }
        // QtTest can't type Key_Select (it aborts), so that one goes through the page's own key check.
        function searchKey(k) {
            if (k !== Qt.Key_Select) { keyClick(k); return }
            if (cur().isSearchKey(k)) cur().search(true)
        }
        // Search from the home screen; k = key that starts it, 0 = let it run by itself.
        function searchFor(text, k, label) {
            homeSelect("search")
            type(text)
            if (k) { wait(50); searchKey(k) }
            waitFor(function () { return cur().lastQuery === text && !cur().loading }, 20000); wait(300)
            log("search " + label + ": " + cur().items.count + " rows, error=" + cur().errorText)
            check(cur().lastQuery === text && cur().items.count > 0, label + ": finds something for '" + text + "'")
            check(cur().list.activeFocus === (k !== 0), label + ": cursor " + (k ? "moves into the results" : "stays in the box"))
        }

        function test_flow() {
            appLoader.active = true
            waitFor(function () { return appLoader.status === Loader.Ready }, 5000)
            waitFor(function () { return Downloads.available }, 8000)
            check(Downloads.available, "PyOtherSide loaded (" + Downloads.problem + ")")

            // ================= first run: setup page appears =================
            waitFor(function () { return ps().depth === 2 }, 3000); settle()
            log("first run"); snap("setup")
            check(cur().firstRun === true, "first run shows the source picker")
            check(rowTitles().indexOf("Jellyfin") >= 0 && rowTitles().indexOf("Subsonic") >= 0, "3 choices: " + rowTitles())

            // ---- Local: folder picker ----
            selectId("local"); ok(); waitLoaded()
            log("picker roots: " + rowTitles()); snap("picker-roots")
            check(select(function (r) { return r.title.indexOf("Phone · Music") === 0 }) >= 0, "Phone · Music offered")
            ok(); waitLoaded()
            log("picker Music: " + rowTitles())
            check(selectId("/root/Music/TestMusic") >= 0, "TestMusic folder listed")
            ok(); waitLoaded()
            log("picker TestMusic"); snap("picker-folder")
            check(cur().items.get(0).itemId === "use", "first row is 'Use this folder'")
            cur().list.currentIndex = 0
            ok(); wait(800); settle()
            log("after pick")
            check(cur().isHome === true && Api.mode === "local", "back home in local mode (" + Api.mode + ")")
            check(Api.localFolders[0] === "/root/Music/TestMusic", "folder saved: " + Api.localFolders)
            waitFor(function () { return Api.libraryRevision > 0 }, 20000)
            check(Api.scanCount === 10, "scanned 10 songs (" + Api.scanCount + " " + Api.scanError + ")")
            wait(500); snap("home-local")
            check(rowIndex(function (r) { return r.itemId === "downloads" }) < 0, "no Downloads row in local mode")

            check(cur().description === "Local Music", "home says Local Music (" + cur().description + ")")
            root.sysBack = 0
            keyClick(Qt.Key_Back); settle()
            check(root.sysBack === 2 && ps().depth === 1, "Back on home is left to the system (" + root.sysBack + ")")
            homeSelect("albums"); waitLoaded(); root.sysBack = 0
            keyClick(Qt.Key_Back); settle()
            check(root.sysBack === 0 && ps().depth === 1, "Back on a sub-page only goes home")

            homeSelect("artists"); waitLoaded()
            log("local artists: " + rowTitles()); snap("local-artists")
            check(cur().items.count === 5, "5 album artists")
            selectId(cur().items.get(0).itemId); ok(); waitLoaded()
            log("local artist: " + rowTitles())
            check(rowIndex(function (r) { return r.itemId === "download" }) < 0, "no download row for local artist")
            homeSelect("albums"); waitLoaded()
            log("local albums: " + rowTitles())
            select(function (r) { return r.title === "Copper Age" }); ok(); waitLoaded()
            log("local album"); snap("local-album")
            check(cur().songs.length === 2 && cur().actionCount === 4, "album: 2 songs, 4 action rows (no download)")
            cur().list.currentIndex = 4
            // hold OK → options
            keyPress(Qt.Key_Return); wait(900); keyRelease(Qt.Key_Return); settle()
            log("hold OK"); snap("local-song-options")
            check(cur().options !== undefined, "holding OK opens options")
            check(optionIds().indexOf("download") < 0, "no 'Download song' for local files")
            keyClick(Qt.Key_Left); settle()
            check(ps().depth === 3, "Left closes options (depth " + ps().depth + ")")
            keyClick(Qt.Key_Return); wait(200); settle()
            log("play local"); snap("local-nowplaying")
            check(cur().isNowPlaying === true, "OK (tap) plays the song")
            check(String(Player.current.id).indexOf("/root/Music/TestMusic/") === 0, "playing a file: " + (Player.current && Player.current.id))
            // (the test image's GStreamer lacks some codecs; only a missing file would be our bug)
            check(Player.lastError.indexOf("not found") < 0 && Player.lastError.indexOf("open") < 0, "file opens (" + Player.lastError + ")")
            homeSelect("playlists"); waitLoaded()
            check(cur().items.count === 1 && cur().items.get(0).title === "Mix", "m3u playlist found: " + rowTitles())
            ok(); waitLoaded()
            check(cur().songs.length === 2, "playlist has 2 songs")

            searchFor("rivets", 0, "local, typing only"); snap("local-search")
            searchKey(Qt.Key_Select); settle()
            check(cur().list.activeFocus, "OK then moves into the results")
            searchFor("rivets", Qt.Key_Select, "local, Select")
            check(cur().items.get(0).title === "Rivets", "finds the song: " + rowTitles())
            searchFor("brass", Qt.Key_Down, "local, Down")
            searchFor("brass", Qt.Key_Return, "local, Return")
            ok(); waitLoaded()
            check(ps().depth === 3, "OK on a result opens it (" + name() + ")")
            homeSelect("search"); type("zzqx"); searchKey(Qt.Key_Select); wait(800)
            check(cur().items.count === 0 && !cur().loading && cur().emptyText === "No results", "nothing found says so")
            keyClick(Qt.Key_Back); settle()
            check(ps().depth === 1, "Back leaves the search box even with text in it")

            // ================= switch to Jellyfin =================
            homeSelect("settings"); wait(300)
            log("settings local"); snap("settings-local")
            keyClick(Qt.Key_Return); settle()      // Music source
            selectId("jellyfin"); ok()
            login("http://127.0.0.1:8096", "demo", "demo")
            waitFor(function () { return cur().connStatus === "" }, 10000)
            check(cur().description === "Jellyfin", "home says Jellyfin (" + cur().description + ")")
            log("home jellyfin"); snap("home-jellyfin")
            check(Api.mode === "jellyfin" && Api.jfToken.length > 0, "Jellyfin login stored a token")
            check(Player.current === null, "queue cleared when switching source")

            searchFor("brass", Qt.Key_Select, "Jellyfin")
            homeSelect("artists"); waitLoaded()
            log("jf artists: " + rowTitles()); snap("jf-artists")
            check(cur().items.count >= 3, "Jellyfin album artists listed")
            select(function (r) { return r.title === "Brass Tacks" })
            // options on an artist → whole catalogue
            keyClick(Qt.Key_Menu); waitLoaded(); settle()
            log("artist options"); snap("jf-artist-options")
            var jobs0 = Downloads.jobs.length
            chooseOption("download")
            check(lastJobDone() && Downloads.jobs.length === jobs0 + 1, "artist catalogue downloaded")
            var j = Downloads.jobs[Downloads.jobs.length - 1]
            check(j.failed === 0 && j.total === 2, "artist job " + j.name + ": " + j.done + "/" + j.total + " " + j.error)
            waitFor(function () { return nLocal() === 2 }, 5000)
            console.warn("### file: " + Downloads.local[Object.keys(Downloads.local)[0]].path)

            // artist page: download row exists
            ok(); waitLoaded()
            log("jf artist: " + rowTitles())
            check(selectId("download") >= 0, "artist page has 'Download all albums'")
            // album page, saved dots
            select(function (r) { return r.kind === "album" }); ok(); waitLoaded(); wait(500)
            log("jf album"); snap("jf-album-saved")
            check(cur().items.get(5).saved === true, "downloaded song shows the saved dot")
            check(cur().items.get(4).title.indexOf("Delete") === 0, "download row offers delete when all saved")

            // single song download from another album
            homeSelect("albums"); waitLoaded()
            select(function (r) { return r.title === "Woodgrain" }); ok(); waitLoaded()
            cur().list.currentIndex = 6        // 2nd song
            keyClick(Qt.Key_Menu); settle()
            log("song options: " + optionIds()); snap("jf-song-options")
            chooseOption("download")
            check(lastJobDone(), "song job finished")
            waitFor(function () { return nLocal() === 3 }, 5000)
            check(nLocal() === 3, "one more song saved (" + nLocal() + ")")
            check(cur().items.get(6).saved === true && cur().items.get(5).saved === false, "only that song is marked")
            check(cur().items.get(4).title.indexOf("1/2") > 0, "album row says 1/2 saved: " + cur().items.get(4).title)
            // stream the other one
            cur().list.currentIndex = 5
            ok(); wait(500)
            check(Player.isLocal === false, "unsaved song streams")
            keyClick(Qt.Key_Right); wait(800)
            check(Player.isLocal === true, "saved song plays from the file")
            keyClick(Qt.Key_Up); settle()

            homeSelect("downloads"); wait(500)
            log("downloads: " + rowTitles()); snap("jf-downloads")
            check(rowIndex(function (r) { return r.kind === "localalbum" }) >= 0, "downloads page lists albums")

            // ================= switch to Subsonic =================
            homeSelect("settings"); wait(300)
            keyClick(Qt.Key_Return); settle()
            selectId("subsonic"); ok()
            login("https://demo.navidrome.org", "demo", "demo")
            waitFor(function () { return cur().connStatus === "" }, 10000)
            check(cur().description === "Navidrome", "home says Navidrome (" + cur().description + ")")
            check(Api._values().serverType === "navidrome", "server type is saved")
            log("home subsonic"); snap("home-subsonic")
            check(Api.mode === "subsonic", "Subsonic login ok")
            searchFor("love", Qt.Key_Select, "Navidrome")
            homeSelect("albums"); waitLoaded()
            check(cur().items.count > 0, "Navidrome albums: " + cur().items.count)
            cur().list.currentIndex = 3
            keyClick(Qt.Key_Menu); waitLoaded(); settle()
            log("album options: " + optionIds())
            check(optionIds().indexOf("download") >= 0 && optionIds().indexOf("artist") >= 0, "album options: download + go to artist")
            keyClick(Qt.Key_Left); settle()
            ok(); waitLoaded()
            log("subsonic album: " + cur().items.count + " rows, loading=" + cur().loading)
            var before = nLocal()
            cur().list.currentIndex = 5
            keyClick(Qt.Key_Menu); settle()
            chooseOption("download")
            check(lastJobDone(), "subsonic song job finished")
            waitFor(function () { return nLocal() === before + 1 }, 5000)
            check(nLocal() === before + 1, "subsonic single song saved")

            // ================= back to local: no picker needed =================
            homeSelect("settings"); wait(300)
            keyClick(Qt.Key_Return); settle()
            selectId("local"); ok(); wait(500); settle()
            check(cur().isHome === true && Api.mode === "local", "switching back to local keeps the folders")
            check(rowIndex(function (r) { return r.itemId === "downloads" }) >= 0, "Downloads row shows in local mode once there are downloads")

            homeSelect("settings"); wait(300)
            log("settings"); snap("settings-local-2")

            coverLoader.active = true; wait(300)
            check(coverLoader.status === Loader.Ready, "cover loads")
            console.warn("### FAILURES " + failures)
        }
    }
}
