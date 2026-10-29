<div align="center">
  <img src="Lune/Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png" width="20%" style="border-radius: 22%;" />
  <br><br>
  <p align="center">
    <img src="https://img.shields.io/badge/Platform-iOS%2018%2B%20%7C%20iOS%2026-blue?style=for-the-badge&logo=apple&logoColor=white" />
    <img src="https://img.shields.io/badge/Swift-6.0%20%7C%20SwiftUI-F05138?style=for-the-badge&logo=swift&logoColor=white" />
    <img src="https://img.shields.io/badge/Design-Material%20You-8B5CF6?style=for-the-badge&logo=apple&logoColor=white" />
    <br>
    <a href="https://www.paypal.com/paypalme/TommyZambrano">
      <img src="https://img.shields.io/badge/PayPal-Donate-00457C?style=for-the-badge&logo=paypal&logoColor=white"/>
    </a>
    <a href="https://ko-fi.com/mrdemonc">
      <img src="https://img.shields.io/badge/Ko--fi-Buy me a coffee-FF5E5B?style=for-the-badge&logo=kofi&logoColor=white"/>
    </a>
    <a href="https://github.com/MrDemonc/Lune#-monero-xmr">
      <img src="https://img.shields.io/badge/Monero-Donate-FF6600?style=for-the-badge&logo=monero&logoColor=white"/>
    </a>
  </p>
  <p align="center">
    Offline local music player for iOS built with SwiftUI and AVAudioEngine, bringing the design and features of Lune Android to iPhone.
  </p>
</div>

---

## Screenshots

<div align="center">
<table>
<tr>
<td align="center"><img src="screenshots/home.jpg" width="200" alt="Home"><br><sub>Home</sub></td>
<td align="center"><img src="screenshots/now-playing.jpg" width="200" alt="Now Playing"><br><sub>Now Playing</sub></td>
<td align="center"><img src="screenshots/now-playing-fullscreen.jpg" width="200" alt="Full-screen artwork"><br><sub>Full-screen artwork</sub></td>
<td align="center"><img src="screenshots/live-lyrics.jpg" width="200" alt="Live lyrics"><br><sub>Live lyrics</sub></td>
</tr>
<tr>
<td align="center"><img src="screenshots/equalizer.jpg" width="200" alt="Equalizer"><br><sub>Equalizer</sub></td>
<td align="center"><img src="screenshots/audio-controls.jpg" width="200" alt="Audio controls"><br><sub>Audio controls</sub></td>
<td align="center"><img src="screenshots/ai-mixes.jpg" width="200" alt="AI Mixes"><br><sub>AI Mixes</sub></td>
<td align="center"><img src="screenshots/personalized-mixes.jpg" width="200" alt="Personalized mixes"><br><sub>Personalized mixes</sub></td>
</tr>
<tr>
<td align="center"><img src="screenshots/songs.jpg" width="200" alt="All songs"><br><sub>All songs</sub></td>
<td align="center"><img src="screenshots/recently-added.jpg" width="200" alt="Recently added"><br><sub>Recently added</sub></td>
<td align="center"><img src="screenshots/artists.jpg" width="200" alt="Artists"><br><sub>Artists</sub></td>
<td align="center"><img src="screenshots/folders.jpg" width="200" alt="Folder browser"><br><sub>Folder browser</sub></td>
</tr>
<tr>
<td align="center"><img src="screenshots/playlists.jpg" width="200" alt="Playlists"><br><sub>Playlists</sub></td>
<td align="center"><img src="screenshots/playlist-detail.jpg" width="200" alt="Playlist"><br><sub>Playlist</sub></td>
<td align="center"><img src="screenshots/settings.jpg" width="200" alt="Settings"><br><sub>Settings</sub></td>
<td align="center"><img src="screenshots/about.jpg" width="200" alt="About"><br><sub>About</sub></td>
</tr>
</table>
</div>

## Features

- **Playback & Library**: Plays local audio files (MP3, FLAC, ALAC, AAC, WAV, AIFF) imported from the Files app or iCloud, organized by songs, albums, artists, genres, folders, and playlists.
- **Playlists**: Create playlists with automatic 2x2 collage covers generated from the first four tracks.
- **Player Customization**: Switch between Material You and Liquid Glass styles, light/dark/system themes, ambient artwork blur across screens, optional full-screen album art in Now Playing, cover shapes (Squircle, Square, Spinning Vinyl), and an animated wavy progress bar.
- **Equalizer & Effects**: Built-in 10-band EQ (31 Hz – 16 kHz) with presets, bass boost, reverb, pitch shift, playback speed (0.5x – 2.0x), and sleep timer.
- **Visualizer**: 48-band real-time FFT spectrum analyzer powered by Accelerate (`vDSP`).
- **Lyrics**: Synchronized `.lrc` and embedded lyrics with online fallback (LRCLIB / Vagalume), tap-to-seek lines, alignment toggle, and manual timing offset controls.
- **Background & Lock Screen**: Full `MPNowPlayingInfoCenter` metadata and `MPRemoteCommandCenter` controls for Lock Screen, Control Center, and AirPods.

## On-Device Mixes

Lune builds queues and mixes locally on your device using play history, completion rates, time-of-day habits, and basic audio heuristics:

- **Smart Shuffle & Continuation**: Automatically queues related tracks when playing from search or reaching the end of a queue.
- **Discovery & Smart Radio**: Mixes familiar favorites with lesser-played tracks from your library.
- **Personalized Mixes**: Daily Flow, Discovery, Energy Boost, Chill & Relax, Time-of-Day mixes, Forgotten Gems, Acoustic & Live, and Artist Radio.

## Privacy

- No analytics SDKs, crash reporters, or user tracking.
- Audio files, playlists, and listening stats stay in local app storage.
- Network access is only used when looking up song lyrics.

## Install from a computer (sideloading)

### 1. Get the IPA

Download the `.ipa` from the **Releases** page. To build it yourself:

1. On GitHub, open **Actions** → **Build Lune iOS Release** → **Run workflow**.
2. Choose `macos` and check `test_build`.
3. When it finishes, download the artifact and unzip it. The `.ipa` is inside.

### 2. Install with Sideloadly (Windows or macOS)

1. On Windows, install **iTunes** and **iCloud** from Apple's website, not from the Microsoft Store. If you have the Store versions, uninstall them and restart the PC.
2. Install [Sideloadly](https://sideloadly.io).
3. Connect the iPhone with a cable and tap **Trust** on the device.
4. Open Sideloadly, drag in the `.ipa`, select your iPhone, enter your Apple ID and click **Start**. You may be asked for your password and a verification code.
5. On the iPhone, enable **Settings → Privacy & Security → Developer Mode** and restart.
6. Go to **Settings → General → VPN & Device Management**, tap your Apple ID and then **Trust**.

### Linux (or if you prefer SideStore)

1. Install `usbmuxd` (on Ubuntu: `sudo apt install usbmuxd`).
2. Download [iloader](https://github.com/nab138/iloader/releases), connect the iPhone, sign in with your Apple ID and install **SideStore**.
3. Enable Developer Mode and trust the profile (steps 5 and 6 above).
4. Finish the setup with the [SideStore guide](https://docs.sidestore.io), send the `.ipa` to the Files app on your iPhone and install it from **My Apps → +**.

### Free Apple ID limits

- The signature lasts **7 days**. Install again (or refresh in SideStore) with the same Apple ID. Don't delete the app, or you will lose your songs and playlists.
- Up to **3 sideloaded apps** at the same time.
- Up to **10 new App IDs** every 7 days.

## Building

### Xcode

```bash
git checkout IOS
open Lune.xcodeproj
```

Select your target device or simulator and run with **⌘ + R**.

### GitHub Actions

This branch includes `.github/workflows/Lune_Build.yml`:

1. Open **Actions** → **Build Lune iOS Release**.
2. Click **Run workflow**.
3. Set `test_build` to `true` to upload the `.ipa` artifact without creating a GitHub Release.
