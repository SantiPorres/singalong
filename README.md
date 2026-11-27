<p align="center">
  <img src="assets/logo.svg" width="160" alt="Singalong logo">
</p>

<h1 align="center">Singalong</h1>

<p align="center">
  Synced lyrics for YouTube Music, shown as subtitles at the top of your Mac's screen.<br>
  Sing along while you work.
</p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue">
</p>

---

Singalong is a small menu bar app. It watches the song playing in **YouTube Music in Google Chrome**, finds time-synced lyrics for it, and shows the current line (plus the next one) in a translucent strip below the menu bar, like karaoke subtitles.

- **Always on top:** stays visible over every window, including full-screen apps and all Spaces.
- **Click-through:** it never blocks clicks, typing or focus.
- **Accurate timing:** it reads the exact playback position, so seeking, pausing and skipping stay in sync.
- **Free lyrics source:** it uses [LRCLIB](https://lrclib.net), which needs no account and no API key.
- **Tiny and native:** Swift + AppKit/SwiftUI, with no dependencies and no Dock icon.
- **English and Spanish:** follows your macOS language, or pick one from the menu.

## Requirements

- macOS 13 Ventura or later (Apple silicon or Intel)
- Google Chrome with YouTube Music open in a tab (`music.youtube.com`)
- Xcode or the Xcode Command Line Tools (`xcode-select --install`) to build

## Install

There are no prebuilt releases yet. Build from source:

```bash
git clone https://github.com/SantiPorres/singalong.git
cd singalong
./build.sh
cp -R build/Singalong.app /Applications/
open /Applications/Singalong.app
```

`build.sh` compiles with `swiftc` directly, so you don't need an Xcode project or SwiftPM. The app is ad-hoc signed for local use.

## One-time setup

1. **Allow Chrome to run JavaScript from Apple Events:**
   in Chrome, open **View › Developer › Allow JavaScript from Apple Events**.
2. **Allow Singalong to control Chrome:**
   macOS asks the first time the app runs. If you missed or denied that prompt, go to
   **System Settings › Privacy & Security › Automation › Singalong** and turn on **Google Chrome**.
3. *(Optional)* **Launch at login:** go to **System Settings › General › Login Items** and add Singalong.

Until a permission is granted, the overlay itself tells you which step is missing.

## Usage

Play something on YouTube Music and the lyrics appear at the top of the screen. The 🎤 menu bar icon gives you:

| Option | What it does |
| --- | --- |
| Show / hide subtitles | Toggle the overlay (⌘L while the menu is open) |
| Shift lyrics ±0.5 s | Fix lyrics that run early or late. The offset is saved |
| Text size | Small, medium, large or huge |
| Show next line | Preview the upcoming line under the current one |
| Search lyrics again | Retry the lyrics lookup for the current song |
| Language | Automatic (follows macOS), English or Español |

The overlay dims while playback is paused and hides after 20 seconds of pause, or when no YouTube Music tab is open.

## How it works

```
YouTube Music tab ──AppleScript + JS──▶ title, artist, album, position (every 0.5 s)
                                              │
                                              ▼
                                  LRCLIB lookup (cached per track)
                                              │
                                              ▼
                     LRC parser ──▶ current line at (position + offset) ──▶ overlay
```

1. **Now playing:** every 0.5 s, Singalong runs a short JavaScript snippet in the `music.youtube.com` tab through Chrome's AppleScript `execute javascript` command. It reads `navigator.mediaSession.metadata` for the track info, and the `<video>` element's `currentTime` and `paused`.
2. **Lyrics:** it looks up the track on LRCLIB, first with an exact match (title, artist, album and duration), then with a search. The title is cleaned of noise like "(Official Video)" first.
   - Synced (LRC) lyrics are preferred.
   - If only plain lyrics exist, it spreads them across the song and marks them with "≈".
3. **Smooth timing:** between polls it extrapolates the position from the system clock, so lines change on time.

## Privacy

Singalong only reads the YouTube Music tab. It sends the song's title, artist, album and duration to `lrclib.net` to fetch lyrics, and nothing else leaves your Mac. There is no analytics, no account and no tracking.

## Troubleshooting

- **Nothing shows up:** check that the music tab URL starts with `https://music.youtube.com` and that both permissions above are on. The menu bar item shows the current status.
- **"No lyrics available":** LRCLIB has no lyrics for that track. Live versions, remixes and very new songs are the usual cases. You can [contribute lyrics to LRCLIB](https://lrclib.net).
- **The permission prompt shows up again after rebuilding:** ad-hoc signatures change on every build, so macOS treats each build as a new app. Re-allow it in Automation settings.
- **`swift build` crashes or the SDK doesn't match the compiler:** use `./build.sh`. It picks a compatible SDK.

## Roadmap ideas

- Safari and Arc support
- Global hotkey to show or hide the overlay
- Drag to reposition, and per-display placement
- More UI languages
- Signed and notarized releases

Contributions are welcome. Open an issue or a pull request.

## Acknowledgements

- [LRCLIB](https://lrclib.net) for the free, open lyrics database.

## License

[MIT](LICENSE) © 2026 SantiPorres

*Singalong is not affiliated with YouTube, Google or LRCLIB.*
