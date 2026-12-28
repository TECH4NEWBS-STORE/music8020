pragma Singleton
import QtQuick 2.0
import QtQuick.LocalStorage 2.0
import "../py"

// One library API over three sources, plus persisted settings.
//   mode "local"    – music files on the phone / SD card (Python scanner, works offline)
//   mode "subsonic" – Subsonic REST API (Navidrome, Airsonic, Gonic, ...)
//   mode "jellyfin" – Jellyfin REST API
// Every backend answers with the same shapes:
//   artist   {id, name, albumCount, coverArt}
//   album    {id, name, artist, artistId, year, songCount, duration, coverArt}
//   song     {id, title, artist, artistId, album, albumId, albumArtist, coverArt, duration, track, disc, suffix}
//   playlist {id, name, songCount, duration, coverArt}
Item {
    id: api

    // ---------- source ----------
    property string mode: ""                 // "" until set up
    // Subsonic
    property string serverUrl: ""
    property string username: ""
    property string password: ""
    property bool legacyAuth: false          // send p=enc:<hex> instead of token+salt
    // Jellyfin
    property string jfUrl: ""
    property string jfUser: ""
    property string jfToken: ""
    property string jfUserId: ""
    property string jfServerName: ""
    // Local
    property var localFolders: []
    // Shared
    property int maxBitRate: 0               // 0 = original quality
    property string downloadLocation: "device"
    property int downloadBitRate: 0          // 0 = original file
    property string deviceId: ""
    property string serverInfo: ""
    property string serverType: ""           // what the Subsonic server calls itself, e.g. "navidrome"
    property bool loaded: false

    // Local library scan state
    property bool scanning: false
    property int scanCount: 0
    property string scanError: ""
    property int libraryRevision: 0

    signal sourceChanged()

    readonly property bool configured: mode === "local" ? localFolders.length > 0
                                     : mode === "subsonic" ? (serverUrl.length > 0 && username.length > 0)
                                     : mode === "jellyfin" ? (jfUrl.length > 0 && jfToken.length > 0 && jfUserId.length > 0)
                                     : false
    readonly property bool isServer: mode === "subsonic" || mode === "jellyfin"
    readonly property bool canDownload: isServer
    readonly property string clientName: "Music8020"
    readonly property string clientVersion: "0.3.7"
    readonly property string apiVersion: "1.16.1"
    readonly property var bitRates: [0, 320, 256, 192, 160, 128, 96, 64]

    function modeName(m) {
        if (m === undefined) m = mode
        return m === "local" ? qsTr("Music on this phone") : m === "subsonic" ? qsTr("Subsonic server")
             : m === "jellyfin" ? qsTr("Jellyfin server") : qsTr("Not set up")
    }
    // Short name of what we're connected to, for the home screen.
    function sourceName() {
        if (mode === "local") return qsTr("Local Music")
        if (mode === "jellyfin") return "Jellyfin"
        if (mode !== "subsonic") return ""
        return serverType ? serverType.charAt(0).toUpperCase() + serverType.substring(1) : "Subsonic"
    }
    function accountText() {
        if (mode === "subsonic") return username + " @ " + _host(serverUrl)
        if (mode === "jellyfin") return jfUser + " @ " + (jfServerName || _host(jfUrl))
        if (mode === "local") return localFolders.length === 1 ? _shortPath(localFolders[0])
                                                                : qsTr("%1 folders").arg(localFolders.length)
        return ""
    }
    function _host(u) { return String(u).replace(/^https?:\/\//, "").replace(/\/+$/, "") }
    function _shortPath(p) { return String(p).replace(/^\/home\/[^\/]+\//, "~/").replace(/^\/run\/media\/[^\/]+\//, "SD: ") }

    // Album lists the Home screen can offer for this source.
    function albumLists() {
        if (mode === "subsonic") return ["newest", "recent", "frequent", "starred", "random"]
        if (mode === "jellyfin") return ["newest", "starred", "random"]
        return ["newest", "random"]
    }

    // ---------- settings ----------
    function _db() {
        return LocalStorage.openDatabaseSync("music8020", "", "Music8020 settings", 100000)
    }

    function _apply(k, v) {
        v = String(v)
        if (k === "mode") mode = v
        else if (k === "serverUrl") serverUrl = v
        else if (k === "username") username = v
        else if (k === "password") password = v
        else if (k === "serverType") serverType = v
        else if (k === "legacyAuth") legacyAuth = (v === "1")
        else if (k === "jfUrl") jfUrl = v
        else if (k === "jfUser") jfUser = v
        else if (k === "jfToken") jfToken = v
        else if (k === "jfUserId") jfUserId = v
        else if (k === "jfServerName") jfServerName = v
        else if (k === "localFolders") { try { localFolders = JSON.parse(v) } catch (e) { localFolders = [] } }
        else if (k === "maxBitRate") maxBitRate = parseInt(v) || 0
        else if (k === "downloadLocation") downloadLocation = v
        else if (k === "downloadBitRate") downloadBitRate = parseInt(v) || 0
        else if (k === "deviceId") deviceId = v
    }

    // Settings live in settings.json in the app's data folder (written by Python), which
    // survives closing the app under Sailjail. QML LocalStorage is only a fallback for
    // phones without PyOtherSide: in the sandbox it is wiped when the app closes.
    function load() {
        var db = _db()
        db.transaction(function (tx) {
            tx.executeSql("CREATE TABLE IF NOT EXISTS settings(k TEXT PRIMARY KEY, v TEXT)")
            var rs = tx.executeSql("SELECT k, v FROM settings")
            for (var i = 0; i < rs.rows.length; i++) _apply(rs.rows.item(i).k, rs.rows.item(i).v)
        })
        Py.call("load_settings", [], function (d) {
            var n = 0
            for (var k in d) { _apply(k, d[k]); n++ }
            _loadDone(n === 0)
        }, function () { _loadDone(false) })
    }
    function _loadDone(writeFile) {
        if (!deviceId) { deviceId = "m8020-" + _salt() + _salt(); writeFile = true }
        if (writeFile) save()
        loaded = true
        if (mode === "local" && configured) startScan()
    }

    function _values() {
        return {
            mode: mode, serverUrl: serverUrl, username: username, password: password, serverType: serverType,
            legacyAuth: legacyAuth ? "1" : "0", jfUrl: jfUrl, jfUser: jfUser, jfToken: jfToken,
            jfUserId: jfUserId, jfServerName: jfServerName, localFolders: JSON.stringify(localFolders),
            maxBitRate: String(maxBitRate), downloadLocation: downloadLocation,
            downloadBitRate: String(downloadBitRate), deviceId: deviceId
        }
    }

    function save() {
        var vals = _values()
        Py.call("save_settings", [vals], null, function (e) { console.log("settings not saved: " + e) })
        var db = _db()
        db.transaction(function (tx) {
            tx.executeSql("CREATE TABLE IF NOT EXISTS settings(k TEXT PRIMARY KEY, v TEXT)")
            for (var k in vals)
                tx.executeSql("INSERT OR REPLACE INTO settings(k, v) VALUES(?, ?)", [k, vals[k]])
        })
    }

    // Switch the active source (credentials of the others are kept for switching back).
    function setMode(m) {
        mode = m
        serverInfo = ""
        save()
        if (m === "local") startScan()
        sourceChanged()
    }

    // ---------- local library ----------
    function startScan() {
        if (localFolders.length === 0) return
        scanning = true
        scanError = ""
        scanCount = 0
        Py.call("scan", [localFolders], null, function (e) { api.scanning = false; api.scanError = e })
    }
    function setLocalFolders(list) {
        localFolders = list
        save()
        startScan()
    }
    Connections {
        target: Py
        onEvent: {
            if (name === "scanProgress") { api.scanning = true; api.scanCount = args[0] }
            else if (name === "scanDone") {
                api.scanning = false
                api.scanCount = args[0]
                api.scanError = args[1] || ""
                api.libraryRevision++
            }
        }
    }

    // ---------- helpers ----------
    function _base(u) {
        u = String(u || "").trim()
        if (u.length === 0) return ""
        if (!/^https?:\/\//i.test(u)) u = "http://" + u
        while (u.charAt(u.length - 1) === "/") u = u.substring(0, u.length - 1)
        return u
    }
    function baseUrl() { return _base(mode === "jellyfin" ? jfUrl : serverUrl) }

    function _salt() {
        var chars = "abcdefghijklmnopqrstuvwxyz0123456789", s = ""
        for (var i = 0; i < 12; i++) s += chars.charAt(Math.floor(Math.random() * chars.length))
        return s
    }
    function _hex(str) {
        var bytes = unescape(encodeURIComponent(str)), out = ""
        for (var i = 0; i < bytes.length; i++) {
            var h = bytes.charCodeAt(i).toString(16)
            out += (h.length < 2 ? "0" : "") + h
        }
        return out
    }
    function _qs(params) {
        var out = []
        for (var k in params) {
            if (params[k] === undefined || params[k] === null || params[k] === "") continue
            out.push(k + "=" + encodeURIComponent(params[k]))
        }
        return out.join("&")
    }
    // file:// URL for a local path, safe for '#', '?' and spaces.
    function fileUrl(p) {
        p = String(p)
        if (p.indexOf("file://") === 0) p = p.substring(7)
        return "file://" + p.split("/").map(encodeURIComponent).join("/")
    }

    function arr(x) {
        if (x === undefined || x === null) return []
        return Array.isArray(x) ? x : [x]
    }
    function fmtTime(sec) {
        sec = Math.max(0, Math.floor(sec || 0))
        var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60
        var ss = (s < 10 ? "0" : "") + s
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + ss
        return m + ":" + ss
    }
    function plural(n, one, many) { return n + " " + (n === 1 ? one : many) }

    // ---------- media URLs ----------
    function streamUrl(id) {
        if (mode === "local") return fileUrl(id)
        if (mode === "jellyfin") return _jfAudioUrl(id, maxBitRate)
        // No estimateContentLength: servers cut a converted song off at a wrong estimate.
        var p = { id: id }
        if (maxBitRate > 0) { p.maxBitRate = maxBitRate; p.format = "mp3" }
        return _subUrl("stream", p)
    }
    function downloadUrl(id) {
        if (mode === "jellyfin") return _jfAudioUrl(id, downloadBitRate)
        if (downloadBitRate > 0) return _subUrl("stream", { id: id, maxBitRate: downloadBitRate, format: "mp3" })
        return _subUrl("download", { id: id })
    }
    function coverUrl(id, size) {
        if (!id) return ""
        id = String(id)
        if (id.indexOf("file://") === 0 || id.charAt(0) === "/") return fileUrl(id)
        if (mode === "jellyfin")
            return _base(jfUrl) + "/Items/" + id + "/Images/Primary?" + _qs({ maxWidth: size || 300, maxHeight: size || 300,
                                                                               quality: 90, api_key: jfToken })
        if (mode === "subsonic") return _subUrl("getCoverArt", { id: id, size: size || 300 })
        return ""
    }

    // ================= Subsonic =================
    function _subAuth() {
        var q = "u=" + encodeURIComponent(username)
        if (legacyAuth) q += "&p=enc:" + _hex(password)
        else {
            var salt = _salt()
            q += "&t=" + Qt.md5(password + salt) + "&s=" + salt
        }
        return q + "&v=" + apiVersion + "&c=" + clientName
    }
    function _subUrl(method, params) {
        var q = _qs(params || {})
        return _base(serverUrl) + "/rest/" + method + "?" + _subAuth() + "&f=json" + (q ? "&" + q : "")
    }
    function _sub(method, params, onOk, onFail) {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (xhr.status !== 200) {
                if (onFail) onFail(xhr.status === 0 ? qsTr("Can't reach the server")
                                                    : qsTr("Server returned HTTP %1").arg(xhr.status))
                return
            }
            var r
            try { r = JSON.parse(xhr.responseText)["subsonic-response"] } catch (e) { r = null }
            if (!r) { if (onFail) onFail(qsTr("Not a Subsonic server (check the URL)")); return }
            if (r.status !== "ok") {
                if (onFail) onFail(r.error && r.error.message ? r.error.message : qsTr("Server error"))
                return
            }
            // Remembered, so the name is right at the next start and offline too.
            if (r.type && r.type !== serverType) { serverType = r.type; save() }
            if (r.type) serverInfo = r.type + (r.serverVersion ? " " + r.serverVersion : "")
            if (onOk) onOk(r)
        }
        xhr.open("GET", _subUrl(method, params))
        xhr.send()
    }
    function _subSong(s) {
        var aa = s.displayAlbumArtist || (s.albumArtists && s.albumArtists.length ? s.albumArtists[0].name : "")
        return {
            id: String(s.id), title: s.title || "", artist: s.artist || "",
            artistId: s.artistId ? String(s.artistId) : "",
            album: s.album || "", albumId: s.albumId ? String(s.albumId) : "", albumArtist: aa || "",
            coverArt: s.coverArt ? String(s.coverArt) : "", duration: s.duration || 0,
            track: s.track || 0, disc: s.discNumber || 1, suffix: s.suffix || ""
        }
    }
    function _subAlbum(a) {
        return { id: String(a.id), name: a.name || a.title || "", artist: a.artist || "",
                 artistId: a.artistId ? String(a.artistId) : "", year: a.year || 0,
                 songCount: a.songCount || 0, duration: a.duration || 0, coverArt: a.coverArt ? String(a.coverArt) : "" }
    }
    function _subArtist(a) {
        return { id: String(a.id), name: String(a.name), albumCount: a.albumCount !== undefined ? Number(a.albumCount) : -1,
                 coverArt: a.coverArt ? String(a.coverArt) : "" }
    }

    // ================= Jellyfin =================
    function _jfAuthHeader() {
        return 'MediaBrowser Client="' + clientName + '", Device="Callback 8020", DeviceId="' + deviceId
               + '", Version="' + clientVersion + '"' + (jfToken ? ', Token="' + jfToken + '"' : "")
    }
    function _jfAudioUrl(id, kbps) {
        var b = _base(jfUrl) + "/Audio/" + id
        if (kbps > 0) return b + "/stream.mp3?" + _qs({ audioCodec: "mp3", audioBitRate: kbps * 1000, deviceId: deviceId, api_key: jfToken })
        return b + "/stream?" + _qs({ static: "true", deviceId: deviceId, api_key: jfToken })
    }
    function _jf(method, path, query, body, onOk, onFail, baseOverride) {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (xhr.status === 401) {
                if (onFail) onFail(jfToken ? qsTr("Login expired. Log in again in Settings.") : qsTr("Wrong username or password"))
                return
            }
            if (xhr.status < 200 || xhr.status >= 300) {
                if (onFail) onFail(xhr.status === 0 ? qsTr("Can't reach the server")
                                                    : qsTr("Server returned HTTP %1").arg(xhr.status))
                return
            }
            var r = null
            if (xhr.responseText.length > 0) {
                try { r = JSON.parse(xhr.responseText) } catch (e) {
                    if (onFail) onFail(qsTr("Not a Jellyfin server (check the URL)"))
                    return
                }
            }
            if (onOk) onOk(r)
        }
        var q = _qs(query || {})
        xhr.open(method, (baseOverride || _base(jfUrl)) + path + (q ? "?" + q : ""))
        xhr.setRequestHeader("X-Emby-Authorization", _jfAuthHeader())
        xhr.setRequestHeader("Authorization", _jfAuthHeader())
        if (jfToken) xhr.setRequestHeader("X-Emby-Token", jfToken)
        if (body !== null && body !== undefined) {
            xhr.setRequestHeader("Content-Type", "application/json")
            xhr.send(JSON.stringify(body))
        } else xhr.send()
    }
    function _jfItems(query, ok, fail) {
        _jf("GET", "/Users/" + jfUserId + "/Items", query, null, function (r) {
            ok(r && r.Items ? r.Items : [], r ? (r.TotalRecordCount || 0) : 0)
        }, fail)
    }
    readonly property string _jfSongFields: "MediaSources,ParentId"
    function _jfSuffix(s) {
        var c = s.Container || (s.MediaSources && s.MediaSources.length ? s.MediaSources[0].Container : "") || ""
        c = String(c).toLowerCase()
        if (c.indexOf("m4a") >= 0 || c.indexOf("mp4") >= 0) return "m4a"
        if (c === "ogg" && s.MediaSources && s.MediaSources.length) {
            var st = s.MediaSources[0].MediaStreams || []
            for (var i = 0; i < st.length; i++) if (st[i].Type === "Audio" && st[i].Codec === "opus") return "opus"
        }
        return c.split(",")[0] || "mp3"
    }
    function _jfSong(s) {
        var aa = s.AlbumArtist || (s.AlbumArtists && s.AlbumArtists.length ? s.AlbumArtists[0].Name : "")
        var aid = s.AlbumArtists && s.AlbumArtists.length ? s.AlbumArtists[0].Id
                : (s.ArtistItems && s.ArtistItems.length ? s.ArtistItems[0].Id : "")
        return {
            id: String(s.Id), title: s.Name || "",
            artist: s.Artists && s.Artists.length ? s.Artists.join(", ") : aa,
            artistId: aid ? String(aid) : "", album: s.Album || "", albumId: s.AlbumId ? String(s.AlbumId) : "",
            albumArtist: aa || "",
            coverArt: s.AlbumId && s.AlbumPrimaryImageTag ? String(s.AlbumId)
                    : (s.ImageTags && s.ImageTags.Primary ? String(s.Id) : ""),
            duration: Math.round((s.RunTimeTicks || 0) / 10000000), track: s.IndexNumber || 0,
            disc: s.ParentIndexNumber || 1, suffix: _jfSuffix(s)
        }
    }
    function _jfAlbum(a) {
        var aa = a.AlbumArtist || (a.AlbumArtists && a.AlbumArtists.length ? a.AlbumArtists[0].Name : "")
        return { id: String(a.Id), name: a.Name || "", artist: aa || "",
                 artistId: a.AlbumArtists && a.AlbumArtists.length ? String(a.AlbumArtists[0].Id) : "",
                 year: a.ProductionYear || 0, songCount: a.ChildCount || a.SongCount || 0,
                 duration: Math.round((a.RunTimeTicks || 0) / 10000000),
                 coverArt: a.ImageTags && a.ImageTags.Primary ? String(a.Id) : "" }
    }
    function _jfArtist(a) {
        return { id: String(a.Id), name: a.Name || "", albumCount: a.AlbumCount !== undefined ? a.AlbumCount : -1,
                 coverArt: a.ImageTags && a.ImageTags.Primary ? String(a.Id) : "" }
    }
    function _jfSortSongs(list) {
        return list.sort(function (a, b) { return (a.disc - b.disc) || (a.track - b.track) })
    }

    // Log in to Jellyfin; on success stores the token (the password is not kept).
    function jellyfinLogin(url, user, pass, ok, fail) {
        var base = _base(url), oldToken = jfToken
        jfToken = ""
        var failed = function (e) { jfToken = oldToken; fail(e) }
        _jf("POST", "/Users/AuthenticateByName", null, { Username: user, Pw: pass }, function (r) {
            if (!r || !r.AccessToken || !r.User) { failed(qsTr("Unexpected answer from the server")); return }
            jfUrl = url.trim()
            jfUser = user
            jfToken = r.AccessToken
            jfUserId = r.User.Id
            jfServerName = r.ServerName || ""
            save()
            ok()
        }, failed, base)
    }

    // Check Subsonic details; they are kept only if the server accepts them.
    function subsonicLogin(url, user, pass, ok, fail) {
        var old = [serverUrl, username, password, serverType]
        serverUrl = url.trim(); username = user.trim(); password = pass; serverType = ""
        _sub("ping", {}, function () { save(); ok() }, function (e) {
            serverUrl = old[0]; username = old[1]; password = old[2]; serverType = old[3]
            fail(e)
        })
    }

    // ================= library calls (all three sources) =================
    function _py(name, args, ok, fail) { Py.call(name, args, ok, fail) }
    function _notReady(fail) {
        if (!configured) { if (fail) fail(qsTr("No music source set up yet. Open Settings.")); return true }
        return false
    }

    function ping(ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("ping", {}, function () { ok() }, fail)
        else if (mode === "jellyfin") _jf("GET", "/System/Info", null, null, function (r) {
            if (r) serverInfo = "Jellyfin " + (r.Version || "")
            ok()
        }, fail)
        else _py("info", [], function () { ok() }, fail)
    }

    // Album artists only (artists with at least one album of their own).
    function getArtists(ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getArtists", {}, function (r) {
            var out = [], groups = arr(r.artists && r.artists.index)
            for (var i = 0; i < groups.length; i++) {
                var l = arr(groups[i].artist)
                for (var j = 0; j < l.length; j++) {
                    var a = _subArtist(l[j])
                    if (a.albumCount !== 0) out.push(a)
                }
            }
            ok(out)
        }, fail)
        else if (mode === "jellyfin") _jf("GET", "/Artists/AlbumArtists", { userId: jfUserId, SortBy: "SortName",
                                                                            Recursive: "true", Fields: "ChildCount" }, null,
            function (r) { ok(arr(r && r.Items).map(_jfArtist)) }, fail)
        else _py("artists", [], ok, fail)
    }

    function getArtistAlbums(id, ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getArtist", { id: id }, function (r) {
            var l = arr(r.artist && r.artist.album).map(_subAlbum)
            l.sort(function (a, b) { return (b.year || 0) - (a.year || 0) })
            ok(l)
        }, fail)
        else if (mode === "jellyfin") _jfItems({ AlbumArtistIds: id, IncludeItemTypes: "MusicAlbum", Recursive: "true",
                                                 SortBy: "ProductionYear,SortName", SortOrder: "Descending",
                                                 Fields: "ChildCount" },
            function (items) { ok(items.map(_jfAlbum)) }, fail)
        else _py("artist_albums", [id], ok, fail)
    }

    // kind: alphabeticalByName | newest | recent | frequent | starred | random
    function getAlbums(kind, offset, size, ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getAlbumList2", { type: kind, size: size, offset: offset }, function (r) {
            ok(arr(r.albumList2 && r.albumList2.album).map(_subAlbum))
        }, fail)
        else if (mode === "jellyfin") {
            var q = { IncludeItemTypes: "MusicAlbum", Recursive: "true", StartIndex: offset, Limit: size,
                      Fields: "ChildCount", SortBy: "SortName", SortOrder: "Ascending" }
            if (kind === "newest") { q.SortBy = "DateCreated,SortName"; q.SortOrder = "Descending" }
            else if (kind === "random") q.SortBy = "Random"
            else if (kind === "starred") q.Filters = "IsFavorite"
            else if (kind === "recent") { q.SortBy = "DatePlayed"; q.SortOrder = "Descending"; q.Filters = "IsPlayed" }
            else if (kind === "frequent") { q.SortBy = "PlayCount"; q.SortOrder = "Descending"; q.Filters = "IsPlayed" }
            _jfItems(q, function (items) { ok(items.map(_jfAlbum)) }, fail)
        }
        else _py("albums", [kind, offset, size], ok, fail)
    }

    // -> {album, songs}
    function getAlbum(id, ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getAlbum", { id: id }, function (r) {
            var a = r.album || {}
            var songs = arr(a.song).map(_subSong)
            for (var k = 0; k < songs.length; k++) if (!songs[k].albumArtist) songs[k].albumArtist = a.artist || ""
            ok({ album: _subAlbum(a), songs: songs })
        }, fail)
        else if (mode === "jellyfin") {
            _jf("GET", "/Users/" + jfUserId + "/Items/" + id, null, null, function (a) {
                _jfItems({ ParentId: id, IncludeItemTypes: "Audio", Recursive: "true",
                           SortBy: "ParentIndexNumber,IndexNumber,SortName", Fields: _jfSongFields }, function (items) {
                    var album = _jfAlbum(a || {})
                    var songs = _jfSortSongs(items.map(_jfSong))
                    for (var k = 0; k < songs.length; k++) {
                        if (!songs[k].albumArtist) songs[k].albumArtist = album.artist
                        if (!songs[k].coverArt) songs[k].coverArt = album.coverArt
                    }
                    album.songCount = songs.length
                    ok({ album: album, songs: songs })
                }, fail)
            }, fail)
        }
        else _py("album", [id], function (r) { if (r) ok(r); else fail(qsTr("Album not found")) }, fail)
    }

    function getPlaylists(ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getPlaylists", {}, function (r) {
            ok(arr(r.playlists && r.playlists.playlist).map(function (p) {
                return { id: String(p.id), name: p.name || "", songCount: p.songCount || 0,
                         duration: p.duration || 0, coverArt: p.coverArt ? String(p.coverArt) : "" }
            }))
        }, fail)
        else if (mode === "jellyfin") _jfItems({ IncludeItemTypes: "Playlist", Recursive: "true", SortBy: "SortName",
                                                 Fields: "ChildCount" }, function (items) {
            var out = []
            for (var i = 0; i < items.length; i++) {
                var p = items[i]
                if (p.MediaType && p.MediaType !== "Audio") continue
                out.push({ id: String(p.Id), name: p.Name || "", songCount: p.ChildCount || 0,
                           duration: Math.round((p.RunTimeTicks || 0) / 10000000),
                           coverArt: p.ImageTags && p.ImageTags.Primary ? String(p.Id) : "" })
            }
            ok(out)
        }, fail)
        else _py("playlists", [], ok, fail)
    }

    // -> {playlist, songs}
    function getPlaylist(id, ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getPlaylist", { id: id }, function (r) {
            var p = r.playlist || {}
            ok({ playlist: { id: String(p.id), name: p.name || "", songCount: p.songCount || 0,
                             duration: p.duration || 0, coverArt: p.coverArt || "" },
                 songs: arr(p.entry).map(_subSong) })
        }, fail)
        else if (mode === "jellyfin") {
            _jf("GET", "/Users/" + jfUserId + "/Items/" + id, null, null, function (p) {
                _jf("GET", "/Playlists/" + id + "/Items", { userId: jfUserId, Fields: _jfSongFields }, null, function (r) {
                    var songs = arr(r && r.Items).map(_jfSong)
                    var d = 0
                    for (var i = 0; i < songs.length; i++) d += songs[i].duration
                    ok({ playlist: { id: id, name: (p && p.Name) || "", songCount: songs.length, duration: d,
                                     coverArt: p && p.ImageTags && p.ImageTags.Primary ? id : "" },
                         songs: songs })
                }, fail)
            }, fail)
        }
        else _py("playlist", [id], ok, fail)
    }

    // -> {artists, albums, songs}
    function search(q, ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("search3", { query: q, artistCount: 20, albumCount: 40, songCount: 60 }, function (r) {
            var res = r.searchResult3 || {}
            ok({ artists: arr(res.artist).map(_subArtist), albums: arr(res.album).map(_subAlbum),
                 songs: arr(res.song).map(_subSong) })
        }, fail)
        else if (mode === "jellyfin") {
            var out = { artists: [], albums: [], songs: [] }, left = 3
            var done = function () { if (--left === 0) ok(out) }
            _jf("GET", "/Artists/AlbumArtists", { userId: jfUserId, searchTerm: q, Limit: 20 }, null,
                function (r) { out.artists = arr(r && r.Items).map(_jfArtist); done() }, function () { done() })
            _jfItems({ searchTerm: q, IncludeItemTypes: "MusicAlbum", Recursive: "true", Limit: 40, Fields: "ChildCount" },
                     function (items) { out.albums = items.map(_jfAlbum); done() }, function () { done() })
            _jfItems({ searchTerm: q, IncludeItemTypes: "Audio", Recursive: "true", Limit: 60, Fields: _jfSongFields },
                     function (items) { out.songs = items.map(_jfSong); done() }, fail)
        }
        else _py("search", [q], ok, fail)
    }

    function randomSongs(n, ok, fail) {
        if (_notReady(fail)) return
        if (mode === "subsonic") _sub("getRandomSongs", { size: n }, function (r) {
            ok(arr(r.randomSongs && r.randomSongs.song).map(_subSong))
        }, fail)
        else if (mode === "jellyfin") _jfItems({ IncludeItemTypes: "Audio", Recursive: "true", SortBy: "Random",
                                                 Limit: n, Fields: _jfSongFields },
            function (items) { ok(items.map(_jfSong)) }, fail)
        else _py("random_songs", [n], ok, fail)
    }

    // Every song by an album artist, oldest album first.
    function getArtistSongs(id, ok, fail, progress) {
        getArtistAlbums(id, function (albums) {
            albums = albums.slice().reverse()
            var all = [], i = 0
            function step() {
                if (i >= albums.length) { ok(all, albums.length); return }
                if (progress) progress(i, albums.length)
                getAlbum(albums[i++].id, function (r) { all = all.concat(r.songs); step() }, function () { step() })
            }
            step()
        }, fail)
    }

    // Tell the server what's playing. submission=false: now playing, true: played.
    function scrobble(id, submission) {
        if (!configured || !id) return
        if (mode === "subsonic") _sub("scrobble", { id: id, submission: submission ? "true" : "false" })
        else if (mode === "jellyfin") {
            if (submission) _jf("POST", "/Users/" + jfUserId + "/PlayedItems/" + id, null, null)
            else _jf("POST", "/Sessions/Playing", null, { ItemId: id, CanSeek: true, PlayMethod: "DirectStream" })
        }
    }
}
