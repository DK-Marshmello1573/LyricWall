# LyricWall

A lightweight, native macOS live lyrics wallpaper inspired by the split-artwork / ambient-gradient concept. It automatically tracks what you're listening to on **Spotify** or **Apple Music**, fetches **word-synced lyrics from LRCLIB**, and streams **Apple Music animated album artwork** seamlessly when available.

## Features

- **Native macOS desktop wallpaper** (`kCGDesktopWindowLevel`) — sits cleanly behind your desktop icons across Spaces on Main Display or All Displays, plus an optional elevated **Preview Window**.
- **Spotify & Apple Music detection** — zero API keys required; uses macOS distributed playback notifications and Automation scripting.
- **Word-synced lyrics via LRCLIB**:
  - Prioritizes LRCLIB's native **`lyricsfile` YAML word-sync** (`hasWordSync: true`) for exact per-word karaoke highlighting.
  - Also supports **enhanced LRC** inline `<mm:ss.xx>` word timestamps.
  - Gracefully falls back to **line-synced LRC** (with optional smooth sweep interpolation) and plain lyrics.
  - Disk & memory cached under `~/Library/Application Support/LyricWall/`.
- **Apple Music animated artwork** — automatically looks up matching albums via the iTunes Search API and extracts Apple Music's looping HLS (`.m3u8`) motion artwork (`motionDetailSquare` or `motionDetailTall`), working even when you're playing from Spotify.
- **Concept-accurate visual design**:
  - High-res artwork or looping motion cover on the left fading seamlessly into an album-palette ambient gradient on the right.
  - Bold left-aligned scrolling lyrics with progressive distance blur, soft top/bottom edge fade, and sub-pixel feathered karaoke wipe on the active line.
- **Lyric-reactive visual effects** — anchor directly to the word currently being sung (supporting both word-synced and line-synced lyrics), with customizable color modes (**Album Palette**, **Pure White**, **Warm Gold**, **Prismatic**) and intensity (`35%`–`165%`):
  - **Starburst** *(default)* — twinkling 4-point and 5-point stars bursting out of each sung word with trailing stardust.
  - **Sparkle Trail** — fine glowing glints and micro-stars streaming off the moving singing cursor.
  - **Rising Embers** — soft bokeh orbs and glowing fireflies drifting upward with organic sway.
  - **Petal Drift** — translucent glowing petals tumbling gently across a breeze.
  - **Music Notes** — glowing `♪`, `♫`, and `♬` notes popping upward on word onsets.
  - **Sound Ripples** — concentric luminous wave rings expanding behind each sung word.
  - **Word Aura** — a radiant spotlight gliding behind the active word and pulsing on word onsets.
  - **Aurora Ribbon** — a smooth, dual-strand tapered wave that appears once the active line settles and fades out smoothly as lines scroll.
- **Automatic GitHub Releases updates** — periodically checks [DK-Marshmello1573/LyricWall](https://github.com/DK-Marshmello1573/LyricWall/releases) for newer versions, badges the menu bar icon when an update is available, and lets users download, verify, replace, and relaunch in place without uninstalling.
- **Menu bar controls** — play/pause/skip/seek, sync-type & motion badges, visual effects picker, timing offset (`-2.0s` to `+2.0s`), font scale, artwork width balance, blur depth, idle behavior, Launch at Login, manual update check, and one-click re-fetch.

## Build & Run

Requires macOS 14+ and Swift (Xcode Command Line Tools).

```bash
chmod +x build.sh create_dmg.sh
./build.sh
open LyricWall.app
```

To package a distributable DMG (e.g., `LyricWall-1.0.1.dmg`):

```bash
./create_dmg.sh
```

On first launch, macOS will ask permission for **LyricWall** to control **Spotify** and/or **Music** (Automation). Click **Allow** so it can read track metadata and playback position.

If you skipped the prompt, enable it in:
**System Settings → Privacy & Security → Automation → LyricWall**

## Releases & Auto-Updates

LyricWall checks `https://api.github.com/repos/DK-Marshmello1573/LyricWall/releases/latest` automatically on launch and every 6 hours (or manually via **Check Updates** in the menu bar popover).

To publish a new update:
1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Run `./build.sh && ./create_dmg.sh`.
3. Create a GitHub Release tagged `vX.Y.Z` and attach `LyricWall-X.Y.Z.dmg`.

## Project Structure

- [Package.swift](Package.swift) — Swift Package Manager manifest (`macOS 14+`)
- [build.sh](build.sh) — Builds release binary, assembles `LyricWall.app`, ad-hoc signs it
- [create_dmg.sh](create_dmg.sh) — Packages `LyricWall.app` into a compressed `LyricWall-<version>.dmg`
- `Sources/LyricWall/`
  - `main.swift` — Menu bar app lifecycle (`LSUIElement`) & update badge icon
  - `AppState.swift` — Coordinates playback, lyrics, and artwork fetching
  - `AppSettings.swift` — Persisted preferences, effect settings & Launch at Login
  - `UpdateService.swift` — GitHub Releases checker & in-place DMG/ZIP updater
  - `Models.swift` — Shared data types
  - `PlaybackMonitor.swift` — Spotify & Apple Music watcher + smooth playback clock
  - `LyricsfileParser.swift` — LRCLIB YAML `lyricsfile` + enhanced/standard LRC parser
  - `LyricsService.swift` — LRCLIB API client with word-sync ranking & disk cache
  - `ArtworkService.swift` — iTunes Search + Apple Music `editorialVideo` HLS fetcher
  - `ColorExtractor.swift` — Edge-aware album palette extraction
  - `LoopingVideoView.swift` — Silent looping `AVPlayerLayer` for `.m3u8` motion artwork
  - `LyricEffectsEngine.swift` — Pooled CoreAnimation particle, aura & aurora ribbon effects engine
  - `LyricsStageView.swift` — CoreText/CoreAnimation progressive blur, feathered karaoke wipe & active word anchors
  - `WallpaperView.swift` — Fullscreen split wallpaper composition
  - `WallpaperWindowController.swift` — Desktop-level multi-monitor & preview window manager
  - `MenuBarView.swift` — Menu bar popover UI & update banner
