import QtQuick 2.0
import Nemo.KeepAlive 1.2
import "../player"

// Sailfish keeps the phone awake while sound plays, but not in the gap while the
// next song loads. With the screen off it could fall asleep there and stop the album.
// Loaded through a Loader so a missing module never breaks the app.
KeepAlive {
    enabled: Player.active
}
