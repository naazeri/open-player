<p align="center">
  <img src="docs/icon.png" width="128" alt="Open Player icon">
</p>

<h1 align="center">Open Player</h1>

<p align="center">
  A lightweight video and audio player for Apple Silicon Macs, inspired by PotPlayer.<br>
  PotPlayer's keyboard shortcuts, bookmarks and folder playlists, as a native macOS app.
</p>

<p align="center">
  <a href="https://github.com/naazeri/open-player/releases/latest"><b>⬇ Download the latest release</b></a>
  <br>
  <a href="https://github.com/naazeri/open-player/actions/workflows/ci.yml"><img src="https://github.com/naazeri/open-player/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

<p align="center">
  <img src="docs/screenshot.png" width="760" alt="Open Player showing the bookmark menu">
</p>

<p align="center">
  <img src="docs/generated-subtitles.png" width="760" alt="Subtitles generated from speech, and the window that searches them"><br>
  <sub>Subtitles generated on the Mac from what is said, and searching them</sub>
</p>

## Features

- **PotPlayer shortcuts.** Space, arrow-key seeking (5 s, 30 s, 1 min, 5 min), C/X/Z speed,
  PageUp/PageDown for the next file, D/F frame stepping and more. Keys are matched by their
  physical position, so they also work with non-English keyboard layouts. Holding a seek,
  volume or speed key repeats quickly. Every shortcut and step is configurable.
- **Bookmarks.** Press **P** to bookmark the current moment, with a thumbnail. Press **H** for
  a menu of every bookmarked file (most recently changed first, current file in bold). Hover a
  file to see its bookmarks in time order, click one to jump there, right-click to rename or
  delete it. Bookmarks also appear as markers on the seek bar.
- **PotPlayer `.pbf` compatible.** If a PotPlayer bookmark file sits next to a video, Open Player
  reads it, keeps it up to date and treats it as the source of truth, so bookmarks stay in sync
  with PotPlayer on Windows (for example on an external drive).
- **Folder playlist.** Opening a file adds every video and audio file in its folder, in natural
  order (`Episode 2` before `Episode 10`), and plays them one after another. When a file ends,
  an "up next" card with a 4-second countdown, **Cancel** and **Play Now** appears over the dimmed
  last frame (length adjustable, or turn it off, in Settings).
- **Smart window.** The window takes the video's resolution (scaled to fit your screen). Audio
  files get a compact player bar instead of a black box, which grows when there are subtitles to show
  and can be made taller by hand.
- **Streaming.** **File → Open URL…** (⌘U or Ctrl+U) plays direct links to video and audio files and
  `.m3u8` streams: a copied link is filled in, about 30 seconds are buffered ahead, and a dropped
  connection is picked up again where it stopped. Resume and bookmarks work for links too.
- **Media keys.** Headphone and keyboard play/pause, next and previous control the player, and the
  current file appears in Control Center's Now Playing.
- **Resume.** Every file continues where you stopped watching. Pressing Play in an empty player
  opens the last file again.
- **Modern look.** A floating Liquid Glass control bar (macOS 26+) that switches to two rows in
  narrow windows such as portrait videos. Clicking the video pauses or plays it and briefly shows
  ▶︎ / ❚❚, like YouTube.
- **Timeline preview.** Hovering the seek bar shows the frame at that point above it, like
  YouTube, without touching playback: a nearby keyframe right away, the exact frame once the
  mouse rests.
- **Speed control.** The speed is always shown in the control bar. Click it to step through
  1.0× → 1.25× → 1.5× → 1.75× → 2.0× and back to 1.0×; right-click for 1.0×. C/X change it in 0.1 steps.
  Like YouTube, press and hold the right third of the video to play at 2× until you let go.
- **Opens fast.** After you close the window, Open Player keeps running in the background, so the
  next file starts almost instantly (turn this off in **Settings → General** to quit on close).
- **Subtitles.** Same-name subtitles load automatically, with encoding auto-detection
  (Windows-1256 can be forced for older Persian/Arabic `.srt` files), and adjustable font and size.
  Arabic ي/ك in Persian subtitles are shown as ی/ک (can be turned off; Arabic subtitles stay as they are).
- **Generated subtitles.** The bubble button in the control bar (Alt+G) writes subtitles from what is said in
  a Persian or English file, whether or not it already has some. They start at the moment you are watching
  and soon cover the whole file (about a minute or two for a film on an SSD). Save them as `.srt`, or everything that is said as text.
  It runs on your Mac with [TinyASR](https://github.com/dkaraush/tinyasr); no sound is sent anywhere. The
  model (37 MB) is downloaded once, after asking you.
- **Search in speech.** ⌘F or Ctrl+F finds a sentence in the generated text and jumps to it.
- **Fast and efficient.** Built on [mpv](https://mpv.io) with VideoToolbox hardware decoding.
  Plays practically every format: MKV, MP4, AVI, WebM, HEVC, AV1, FLAC, and many more.
- **Blu-ray folders.** Open the folder of a copied (unencrypted) Blu-ray or UHD Blu-ray, the one with
  `BDMV` inside, and the main title plays.
- **Chapters.** Marked on the seek bar, listed under **Playback → Chapters**, and reachable with their own
  buttons and Shift+PageUp/PageDown.
- **Audio and subtitle tracks.** Pick them by name under **Audio & Subtitles** or with a right-click, or load
  an external audio or subtitle file.
- **Backup.** Export settings, shortcuts, bookmarks and resume positions to one file and import
  them on another Mac.
- **Automatic updates.** Open Player checks for a new version once a day, shows what changed, and
  installs it with one click (via [Sparkle](https://sparkle-project.org), signed and verified).
  Can be turned off in Settings.

## Install

1. Download `Open-Player-<version>-macOS-arm64.dmg` from the
   [latest release](https://github.com/naazeri/open-player/releases/latest) and open it.
   (A `.zip` of the same app is there too.)
2. Drag **Open Player** onto the **Applications** shortcut in the window.
3. Open it. The app is not notarized by Apple, so the first launch is blocked:
   open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
   Alternatively, run this once in Terminal:

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Open Player.app"
   ```

To make it your default player, select a video in Finder, press **⌘I**, choose Open Player under
**Open with**, and click **Change All…**.

### Requirements

- A Mac with Apple Silicon (M1 or later).
- The downloadable build needs **macOS 26 or later**, because it bundles libraries built for that
  version. On older macOS versions, build it from source (below); it supports macOS 14 and later.

## Default shortcuts

| Action | Keys |
|---|---|
| Play / pause | Space, click on the video |
| Seek 5 s / 30 s / 1 min / 5 min | ← → · Ctrl+← → (or ⌘+← →) · Shift+← → · Ctrl+Alt+← → |
| Previous / next frame | D / F |
| Speed down / up / normal | X / C / Z |
| Volume / mute | ↑ ↓, mouse wheel / M |
| Previous / next file | PageUp / PageDown (Fn+↑ / Fn+↓ on a MacBook) |
| Add bookmark / bookmark menu | P / H |
| Fullscreen | Enter, Alt+Enter, double-click |
| Jump to time / jump to start | G / Backspace |
| Subtitles: show/hide · cycle · load | Alt+H · Alt+L · Alt+O |
| Subtitle sync − / + / reset | , / . / / |
| Generate subtitles / search in speech | Alt+G / ⌘F, Ctrl+F |
| Audio track / audio sync | Alt+A / Shift+, Shift+. |
| Window size 0.5× / 1× / 1.5× / 2× | 1 / 2 / 3 / 4 |
| Stay on top / playback info | Ctrl+T / Tab |
| Previous / next chapter | Shift+PageUp / Shift+PageDown |
| Load external audio | Alt+Shift+O |
| Open file / open folder / open URL / close | Ctrl+O, F3, ⌘O / F2 / Ctrl+U, ⌘U / F4 |
| Settings / playlist | F5, ⌘, / F6 |
| Save the current frame to the Desktop | Ctrl+E |

Change any of them in **Settings → Shortcuts**. macOS reserves Ctrl+←/→ for switching Spaces; to
use them in the player, turn them off in **System Settings → Keyboard → Keyboard Shortcuts →
Mission Control**, or use the ⌘ variants.

## Build from source

Requirements: Xcode, [Homebrew](https://brew.sh) and [Rust](https://rustup.rs) (for generated subtitles;
Debug builds work without it, see `scripts/build-speech.sh`).

```bash
brew install mpv xcodegen dylibbundler
git clone https://github.com/naazeri/open-player.git
cd open-player
scripts/build.sh release
```

This creates `build/app.noindex/Open Player.app` (with libmpv bundled inside) and a .zip and .dmg next to it.
`scripts/build.sh` without arguments makes a Debug build that links Homebrew's libmpv.
For Xcode, run `xcodegen generate` and open `OpenPlayer.xcodeproj`.

### Project layout

```
OpenPlayer/                   macOS app (AppKit + SwiftUI)
  MPV/                        libmpv wrapper, OpenGL video layer, thumbnails, subtitle letter fix
  Player/                     window, control bar, seek bar, keyboard handling
  Bookmarks/                  H menu, bookmark manager, .pbf sync
  Speech/                     generated subtitles: model download, sound extraction, search window
  Settings/                   settings window, backup
Packages/OpenPlayerCore/      platform-independent logic with unit tests
Speech/open-player-listen/    speech recognition program (Rust, TinyASR), started only while it is needed
scripts/build.sh              build and packaging
scripts/build-speech.sh       builds the speech recognition program
```

### Releasing

Every push runs the tests and a build on GitHub Actions (`.github/workflows/ci.yml`). To publish a
version, set `MARKETING_VERSION` in `project.yml`, add `docs/release-notes/vX.Y.Z.md`, then push a
tag `vX.Y.Z`; `.github/workflows/release.yml` builds the app on a macOS 26 runner and publishes
the release with the .dmg, the .zip and `appcast.xml` for in-app updates.

In-app updates need two things: `CURRENT_PROJECT_VERSION` in `project.yml` must be higher than in
the previous release (Sparkle compares build numbers), and the repository secret
`SPARKLE_PRIVATE_KEY` must hold the update signing key whose public half is `SUPublicEDKey` in
`OpenPlayer/Support/Info.plist`. Keep a backup of that key: without it, existing installs can't be
updated automatically any more.

Releases are signed with the self-signed "Open Player Code Signing" certificate (secrets
`SIGNING_CERTIFICATE_P12`, base64, and `SIGNING_CERTIFICATE_PASSWORD`). It doesn't replace
notarization, but it keeps the app's identity the same from one version to the next, so macOS
keeps the folder permissions people granted. Without the certificate `scripts/build.sh` signs
ad-hoc and warns.

Run the unit tests with:

```bash
cd Packages/OpenPlayerCore && swift test
```

Debug builds accept `OPEN_PLAYER_IPC_SOCKET=/path/to.sock`, which opens mpv's JSON IPC socket.
Besides normal mpv commands, `script-message op-action <action>`, `op-key <down|up> <combo>`,
`op-open <path>` and `op-dump` drive the player for automated checks.

## Data

Settings, the bookmark database, the speech model and generated transcripts live in `~/Library/Application Support/Open Player/`.
Use **File → Export Backup…** to move them to another Mac.

## License

Open Player's source code is released under the [MIT License](LICENSE).

Release builds bundle [mpv](https://github.com/mpv-player/mpv), [FFmpeg](https://ffmpeg.org)
and their dependencies from Homebrew. Those libraries keep their own licenses (GPL/LGPL), and a
release binary as a whole is distributed under the terms of the GPL. Their source code is
available from the linked projects.

[TinyASR](https://github.com/dkaraush/tinyasr), which generates the subtitles, is under the Apache License 2.0.

Open Player is not affiliated with PotPlayer or Kakao.
