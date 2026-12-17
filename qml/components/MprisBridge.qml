import QtQuick 2.0
import Amber.Mpris 1.0
import "../player"

// Exposes playback to the system (lock screen / headset buttons).
// Loaded through a Loader so a missing Amber.Mpris module never breaks the app.
MprisPlayer {
    serviceName: "music8020"
    identity: "Music8020"
    canControl: true
    canPlay: Player.current !== null
    canPause: Player.current !== null
    canGoNext: Player.current !== null && (Player.index < Player.queue.length - 1 || Player.repeatMode === 1)
    canGoPrevious: Player.current !== null
    canSeek: false
    playbackStatus: Player.playing ? Mpris.Playing : (Player.current ? Mpris.Paused : Mpris.Stopped)

    metaData {
        title: Player.current ? Player.current.title : ""
        contributingArtist: Player.current ? Player.current.artist : ""
        albumTitle: Player.current ? Player.current.album : ""
    }

    onPlayRequested: Player.play()
    onPauseRequested: Player.pause()
    onPlayPauseRequested: Player.toggle()
    onStopRequested: Player.pause()
    onNextRequested: Player.next()
    onPreviousRequested: Player.previous()
}
