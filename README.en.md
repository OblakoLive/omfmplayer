# omFM Radio for iOS

A native SwiftUI radio player for nine omFM stations, with background audio, lock screen metadata and AirPlay.

**[Download the iPhone app (.ipa, 8.9 MB)](https://github.com/OblakoLive/omfmplayer/releases/download/v1.3.0-iphone-beta.5/omFMPlayer-1.3.0-build5-iphone-unsigned.ipa)** · [Install from Windows or macOS without Xcode (guide in Russian)](docs/INSTALL_WINDOWS.md)

[1.3.0 prerelease, build 5](https://github.com/OblakoLive/omfmplayer/releases/tag/v1.3.0-iphone-beta.5) for iOS 18.5 or later. Sign the IPA with your own Apple Account using Sideloadly. Free accounts require re-signing every 7 days.

## 1.3.0 — Graphite and Light

- Circular artwork, subtle surface gradients, tactile controls and a station catalog with a persistent mini-player.
- System, Light and Graphite appearance options, remembered between launches.
- Native San Francisco typography through iOS system fonts; no font files bundled.
- Dynamic Type, named VoiceOver controls, increased contrast and Reduce Motion support.
- Explicit paused, connecting, playing and failed states. Two automatic reconnection attempts; play retries after a final failure.
- Track metadata survives pause. Switching stations clears old track data and rejects late metadata/artwork from the previous stream.

The side buttons switch stations. This is live radio, with no track seeking or invented progress.

## For developers: building from source in Xcode

The current project targets **iOS 18.5+** and requires **Xcode 16.4+** with a compatible iOS SDK. Supports iPhone and iPad.

```sh
git clone https://github.com/OblakoLive/omfmplayer.git
cd omfmplayer
open omFMPlayer.xcodeproj
```

Use the shared `omFMPlayer` scheme. Simulator builds need no signing. For a physical device, select your own development team and unique bundle identifier.

[Release v1.3.0](https://github.com/OblakoLive/omfmplayer/releases/tag/v1.3.0) includes source code and a simulator build. To install on a physical iPhone from Windows, use a separate device IPA and sign it with Sideloadly.

## Stations and assets

omFM Main, Rock, Ashes, Coma, Terra, Core, Chill, Café de Paris and Noir. Stream URLs and descriptions are in `omFMPlayer/Station.swift`. Station images are in the root `Assets.xcassets`; app icons are in `omFMPlayer/Assets.xcassets`.

`RadioTheme.swift` defines both palettes, surface treatments and button feedback. `ContentView.swift` contains the player and catalog. `RadioSettingsView.swift` handles appearance. `RadioPlayer.swift` owns playback and metadata.

## Validation

The iOS workflow builds and runs unit/UI tests on an available iPhone Simulator. Its artifact contains the test result bundle, build log and theme screenshots.

```sh
xcodebuild test -project omFMPlayer.xcodeproj -scheme omFMPlayer \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

Replace the simulator name with one installed on your Mac. Automated tests avoid live streams. Live audio, Bluetooth, AirPlay and background behavior still require a physical-device check.

## Data and licensing

Audio and metadata come from station servers. Missing artwork may be looked up with iTunes Search using the track and artist. Music and images belong to their owners. Code is provided under the [MIT license](LICENSE).

iOS app by [NAUTILUS / OblakoLive](https://oblakolive.ru). Full team credits are available in the app.
