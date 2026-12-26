Disclaimer: This was Vibe-coded with Gemini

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
- **Menu bar controls** — play/pause/skip/seek, sync-type & motion badges, timing offset (`-2.0s` to `+2.0s`), font scale, artwork width balance, blur depth, idle behavior, Launch at Login, and one-click re-fetch.

## Build & Run

Requires macOS 14+ and Swift (Xcode Command Line Tools).

```bash
chmod +x build.sh
./build.sh
open LyricWall.app
```

On first launch, macOS will ask permission for **LyricWall** to control **Spotify** and/or **Music** (Automation). Click **Allow** so it can read track metadata and playback position.

If you skipped the prompt, enable it in:
**System Settings → Privacy & Security → Automation → LyricWall**

## Project Structure

- [Package.swift](Package.swift) — Swift Package Manager manifest (`macOS 14+`)
- [build.sh](build.sh) — Builds release binary, assembles `LyricWall.app`, ad-hoc signs it
- `Sources/LyricWall/`
  - `main.swift` — Menu bar app lifecycle (`LSUIElement`)
  - `AppState.swift` — Coordinates playback, lyrics, and artwork fetching
  - `AppSettings.swift` — Persisted preferences & Launch at Login
  - `Models.swift` — Shared data types
  - `PlaybackMonitor.swift` — Spotify & Apple Music watcher + smooth playback clock
  - `LyricsfileParser.swift` — LRCLIB YAML `lyricsfile` + enhanced/standard LRC parser
  - `LyricsService.swift` — LRCLIB API client with word-sync ranking & disk cache
  - `ArtworkService.swift` — iTunes Search + Apple Music `editorialVideo` HLS fetcher
  - `ColorExtractor.swift` — Edge-aware album palette extraction
  - `LoopingVideoView.swift` — Silent looping `AVPlayerLayer` for `.m3u8` motion artwork
  - `LyricsStageView.swift` — CoreText/CoreAnimation progressive blur & feathered karaoke wipe
  - `WallpaperView.swift` — Fullscreen split wallpaper composition
  - `WallpaperWindowController.swift` — Desktop-level multi-monitor & preview window manager
  - `MenuBarView.swift` — Menu bar popover UI
