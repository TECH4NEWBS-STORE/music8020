Name:       harbour-music8020
Summary:    Music player for keypad Sailfish phones: local files, Subsonic, Jellyfin
Version:    0.3.7
Release:    1
License:    MIT
BuildArch:  noarch
URL:        https://github.com/TECH4NEWBS-STORE/music8020
Source0:    %{name}-%{version}.tar.gz
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   libsailfishapp-launcher
Requires:   libkeepalive
# Needed for the local library and downloads; server streaming works without it.
Recommends: pyotherside-qml-plugin-python3-qt5
# Replaces the earlier builds under their old names.
Obsoletes:  harbour-flipsonic < 0.2.2
Obsoletes:  harbour-sub8020 < 0.3.0
Provides:   harbour-sub8020 = %{version}-%{release}

# Keep the package readable by Sailfish's older rpm.
%define _binary_payload w9.gzdio
%define _source_payload w9.gzdio
%define _build_id_links none
%global debug_package %{nil}
%global __brp_mangle_shebangs %{nil}

%description
Music8020 plays music from a folder on the phone or SD card (offline), or
streams from a Subsonic-compatible server (Navidrome, Airsonic, Gonic...) or a
Jellyfin server, and downloads songs, albums, whole artists and playlists to
play offline. Built for the Commodore Callback 8020: 480x640 portrait screen,
D-pad navigation, T9 letter jumps and big focus highlights.

%prep
%setup -q

%build

%install
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -r qml python %{buildroot}%{_datadir}/%{name}/
install -D -m 644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
for s in 86 108 128 172 256; do
  install -D -m 644 icons/$s.png %{buildroot}%{_datadir}/icons/hicolor/${s}x${s}/apps/%{name}.png
done

%files
%defattr(-,root,root,-)
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png

%changelog
* Mon Dec 21 2026 Music8020 - 0.3.7-1
- Songs from a server are loaded whole before they play, and the next one is loaded
  while the current one plays: no more silent or cut-off songs, the queue plays on

* Mon Dec 21 2026 Music8020 - 0.3.6-1
- Albums play through: a stream that ends in an error, stalls or drops no longer
  stops the queue, and the phone stays awake while the next song loads

* Sat Dec 19 2026 Music8020 - 0.3.5-1
- Search works with the D-pad centre key and Down, and also runs as you type

* Sat Dec 19 2026 Music8020 - 0.3.4-1
- Back on the main screen closes the app
- The main screen names the source (Navidrome, Subsonic, Jellyfin, Local Music)
  instead of showing the user name and server address

* Sat Dec 19 2026 Music8020 - 0.3.3-1
- Shorter name on the phone: "Music" in the launcher, on the cover and in the app

* Thu Dec 17 2026 Music8020 - 0.3.2-1
- Stay logged in: settings (server logins, source, quality) are now kept in
  ~/.local/share/org.music8020/harbour-music8020/settings.json, which survives
  closing the app under Sailjail

* Wed Dec 16 2026 Music8020 - 0.3.1-1
- Icon: music notes nudged left so they look centred

* Wed Dec 16 2026 Music8020 - 0.3.0-1
- Renamed Sub8020 to Music8020
- First-run choice: music on the phone / SD card, Subsonic server or Jellyfin server
- Local library: scans a folder (tags from MP3, FLAC, Ogg, Opus, M4A), .m3u playlists
- Jellyfin support: browse, stream, download, play reporting
- Options menu (Options/Menu key, hold OK, or long tap): download a single song,
  album, playlist or an artist's whole catalogue; play next; go to album/artist
- Dot marks songs saved on the phone

* Wed Dec 16 2026 Sub8020 - 0.2.2-1
- Icon: music notes centred on the disc

* Wed Dec 16 2026 Sub8020 - 0.2.1-1
- Now Playing: larger cover, block centred on screen (same layout as Pod8020)
- New launcher icon in the stock Sailfish OS style

* Wed Dec 16 2026 Sub8020 - 0.1.0-1
- First test build for the Commodore Callback 8020
