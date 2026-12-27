<div align="center">

This is Vibecoded btw

# LyricWall

**A native macOS live lyrics wallpaper with four distinct visual styles, real-time audio reactivity, a 5-stage semantic lyric engine, and Apple Music animated album artwork.**

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Spotify & Apple Music](https://img.shields.io/badge/Players-Spotify%20%7C%20Apple%20Music-1DB954)](https://github.com/DK-Marshmello1573/LyricWall)
[![Latest Release](https://img.shields.io/github/v/release/DK-Marshmello1573/LyricWall?label=Release&color=007AFF)](https://github.com/DK-Marshmello1573/LyricWall/releases)

<br />

<img src="docs/media/style-kinetic-edit.gif" alt="LyricWall Kinetic Edit Live Demo" width="840" />

</div>

---

## Overview

**LyricWall** runs silently from your macOS menu bar, detects playback automatically from **Spotify** or **Apple Music** with zero API keys, fetches **word-synced lyrics from LRCLIB** (with intelligent track prefetching), streams **Apple Music looping motion artwork** (`.m3u8`), and renders directly onto your macOS desktop behind your icons across Spaces on one or all displays.

---

## Wallpaper Styles

Switch between **4 completely distinct wallpaper styles** anytime from **Settings → Styles** or the menu bar **Style** picker.

### 1. Kinetic Edit
An Apple-commercial–inspired motion-graphic typography edit choreographed automatically off the main thread for every song:
- **12 beat-paced scenes**: Studio Title Intro card with 3D metallic 5-bar reactive waveform, heavy editorial Word-Pop typography, character-by-character Typewriter Blue Caret (`|`) with hyphenated stutter kicks, floating studio-white iPhone Call Pill with concentric radar rings, full-screen crisp iOS Messages with staggered bubbles & popping ❤️ Tapback reactions, 3D flipping Apple Calendar tiles, cracking ❤️ → 💔 heartbreak animations, flanking 3D studio monitor speakers & bass-thumping woofer cone, instant cuts to a Dark Charcoal Apple Music split view, full-bleed artwork overlays, and bespoke contextual hero props.
- **60 fps smooth spring transitions** with motion-blur glide between scenes and tear-free Light ↔ Dark studio crossfades.
- **Customizable look**: Choose **Auto Light & Dark Cuts**, **Studio White**, or **Studio Dark**, plus **Apple Editorial** or **Album Palette** accents.

<div align="center">
  <img src="docs/media/style-kinetic-edit.png" alt="Kinetic Edit Floating iPhone Call Pill" width="820" />
</div>

---

### 2. Live OS Widgets
Turns your desktop into an album-adaptive frosted iOS/macOS Live Activities stage:
- **115+ contextual live widgets & notifications** grouped into 8 searchable categories (Communication & Social, Travel & Maps, Money & Finance, Entertainment & Media, Gaming & Sports, Health & Dining, Devices & System, Home & Utilities)—each individually toggleable.
- **Morphing Dynamic Island**, floating iOS notification banners, and a live-typing **Top Siri / Google Search** popup.
- **Real-time CoreAudio Live Pulse** (`AudioSpectrumMonitor` via macOS 14.2+ CoreAudio Process Tap + `Accelerate` vDSP 18-band FFT) that dances live with your system audio.
- **Literal color-word tinting & inline popping emojis** anchored directly to the spoken word.

<div align="center">
  <img src="docs/media/style-live-os.gif" alt="Live OS Widgets Animated Demo" width="820" />
</div>

<br />

<div align="center">
  <img src="docs/media/style-live-os.png" alt="Live OS Widgets Full Screenshot" width="820" />
</div>

---

### 3. Terminal & Preview
Keeps **your real macOS desktop wallpaper completely intact** and floats two native-looking, album-colored macOS windows directly above your desktop:
- **Draggable & resizable right on the desktop** (first-click drag + bottom-right resize handle, persisted automatically across launches).
- **Fake macOS Preview window** displaying square album artwork or Apple Music animated motion artwork.
- **Fake macOS Terminal window** automatically color-matched to the current album cover, typing every lyric **character-by-character** in sync with the music alongside a live progress bar, timestamps, and blinking block cursor.

<div align="center">
  <img src="docs/media/style-terminal.gif" alt="Terminal & Preview Animated Demo" width="820" />
</div>

---

### 4. Classic Split
The signature full-bleed split wallpaper powered by CoreText and CoreAnimation:
- **Feathered album artwork** (or Apple Music looping HLS motion cover) dissolving seamlessly into an edge-matched ambient gradient.
- **Progressive distance blur** & sub-pixel feathered karaoke wipe on the active line.
- **8 lyric-reactive visual effects** anchored directly to the currently sung word with customizable color modes (**Album Palette**, **Pure White**, **Warm Gold**, **Prismatic**) and intensity (`35%`–`165%`):
  - **Starburst** · **Sparkle Trail** · **Rising Embers** · **Petal Drift** · **Music Notes** · **Sound Ripples** · **Word Aura** · **Aurora Ribbon**

<div align="center">
  <img src="docs/media/style-classic-split.png" alt="Classic Split with Starburst Effect" width="820" />
</div>

---

## Semantic Lyric Engine & Live Reactions

Under the hood, **Live OS Widgets** and **Kinetic Edit** are powered by a fast, zero-cloud, on-device **5-stage NLP & semantic choreography pipeline**:

1. **Linguistic Parser** (`LyricLinguisticParser`) — Slang normalization, Apple `NLTagger` POS & lemmatization, negation scope tracking, and 130+ idiom masks (so *"don't call me selfish"* never triggers a fake phone call, *"broke bread"* shows dining instead of banking, and *"Jordans"* triggers sneakers instead of basketball).
2. **Song-Level Cast & Dialogue Engine** (`LyricEntityAndDialogueEngine`) — Builds a dynamic contact roster per song (`Record Label 💿`, `Old Friends`, `Ex 🚩`, `Mom ❤️`, `Dad`, `Bestie`, or named characters from the song), converts indirect reported speech (*"she say she a virgin"* → *"I'm a virgin"*) cleanly into incoming vs. outgoing text bubbles, and preserves full untruncated multi-line messages across stacked threads.
3. **Hybrid Semantic Classifier** (`LyricSemanticModel`) — Combines lexical/structural scoring with Apple `NLEmbedding` 300-dimensional disambiguation to fire contextual cues right on their exact spoken trigger word.
4. **3,500+ Context-Aware Emoji Lyric Reactions** (`LyricEmojiLexicon`) — Covers 3,400+ words and 130+ multi-word phrases (*"red flag"* → 🚩, *"diamond ring"* → 💍, *"fast car"* → 🏎️, *"ice cold"* → 🥶) with negation & sense disambiguation across both **Live OS** and **Kinetic Edit**.
5. **Literal Color-Word Tinting** (`LyricColorWordResolver`) — Automatically turns 50+ spoken color words (`red`, `blue`, `gold`, `purple`, `emerald`, `pink`, `white`, `black`, etc.) into their actual color with contrast-aware light/dark halos.

---

## Native System Settings UI & Menu Bar Controls

LyricWall includes a clean, macOS System Settings–style configuration window alongside a compact menu bar popover for playback controls, scrubbing, and quick toggles.

<div align="center">
  <img src="docs/media/settings-ui.png" alt="LyricWall System Settings UI" width="760" />
</div>

- **Menu Bar Quick Controls**: Now-playing artwork & interactive scrubber, play/pause/skip, sync-mode & motion badges, Style switcher, per-style quick toggles, idle behavior, preview window toggle, and one-click re-fetch.
- **Word-Synced Lyrics & Prefetching**: Prioritizes LRCLIB YAML `lyricsfile` word-sync, supports enhanced LRC `<mm:ss.xx>` timestamps and line-synced LRC, caches results under `~/Library/Application Support/LyricWall/`, and prefetches upcoming tracks cleanly in the background.
- **Automatic GitHub Releases Auto-Updater**: Checks [DK-Marshmello1573/LyricWall/releases](https://github.com/DK-Marshmello1573/LyricWall/releases) on launch and every 6 hours, badges the menu bar icon when an update is available, and downloads, verifies, replaces, and relaunches in place without uninstalling.

---

## Build & Run

Requires **macOS 14.0+** (Sonoma or newer) and Xcode Command Line Tools (`swift 5.9+`).

```bash
git clone https://github.com/DK-Marshmello1573/LyricWall.git
cd LyricWall
chmod +x build.sh create_dmg.sh
./build.sh
open LyricWall.app
```

To package a distributable DMG:

```bash
./create_dmg.sh
```

### Permissions
On first launch, macOS asks permission for **LyricWall** to read playback status from **Spotify** and/or **Music** (Automation). Click **Allow** so LyricWall can sync to your current track. If skipped, enable it in:

> **System Settings → Privacy & Security → Automation → LyricWall**

For real-time FFT audio reactivity (**Live Pulse** & bass-reactive **Kinetic Edit** speakers), grant **System Audio Recording** when prompted (or toggle it off anytime in Settings).

---

## Publishing Releases (Auto-Updates)

LyricWall checks `https://api.github.com/repos/DK-Marshmello1573/LyricWall/releases/latest` automatically. To publish a new version:

1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Run `./build.sh && ./create_dmg.sh`.
3. Create a GitHub Release tagged `vX.Y.Z` and attach `LyricWall-X.Y.Z.dmg`.

---

## Project Structure

- [Package.swift](Package.swift) — Swift Package Manager manifest (`macOS 14+`)
- [build.sh](build.sh) — Builds release binary, assembles `LyricWall.app`, and ad-hoc signs it
- [create_dmg.sh](create_dmg.sh) — Packages `LyricWall.app` into a compressed `LyricWall-<version>.dmg`
- `Sources/LyricWall/`
  - **Core & Lifecycle**
    - `main.swift` — Menu bar app lifecycle (`LSUIElement`), settings window, & update badge icon
    - `AppState.swift` — Coordinates playback state, lyrics prefetching, artwork, and album palette
    - `AppSettings.swift` — Persisted preferences for all 4 styles, 115 widget toggles, & Launch at Login
    - `Models.swift` — Track, word/line lyrics, and palette data models
    - `PlaybackMonitor.swift` — Spotify & Apple Music observer with smooth playback clock interpolation
    - `WallpaperWindowController.swift` — Multi-monitor desktop-level wallpaper, draggable Terminal/Preview desktop windows, & Preview window manager
    - `UpdateService.swift` — GitHub Releases checker & in-place DMG/ZIP auto-updater
  - **Lyrics, Artwork & Audio**
    - `LyricsService.swift` — LRCLIB API client with word-sync ranking, prefetching, & disk cache
    - `LyricsfileParser.swift` — LRCLIB YAML `lyricsfile`, enhanced LRC, & standard LRC parser
    - `ArtworkService.swift` — iTunes Search + Apple Music `editorialVideo` HLS motion artwork fetcher
    - `ColorExtractor.swift` — Edge-aware dominant & vibrant album palette extractor
    - `LoopingVideoView.swift` — Silent looping `AVPlayerLayer` for `.m3u8` animated artwork
    - `AudioSpectrumMonitor.swift` — macOS 14.2+ CoreAudio Process Tap + Accelerate vDSP 18-band live FFT monitor
  - **Semantic Context & Reaction Engine**
    - `LyricLinguisticParser.swift` — Slang normalizer, POS/lemma tagger, negation scopes, & 130+ idiom masks
    - `LyricEntityAndDialogueEngine.swift` — Song-level contact cast graph & bidirectional iMessage dialogue engine
    - `LyricSemanticModel.swift` — Hybrid concept classifier + `NLEmbedding` 300-dim semantic disambiguator
    - `LyricEmojiLexicon.swift` — 3,500+ curated word & phrase emoji reactions
    - `LyricWidgetSynthesizer.swift` — Entity-aware widget synthesis across 115 categories & notification pacing director
    - `LyricContextEngine.swift` — 5-stage semantic timeline orchestrator & literal color-word resolver
  - **Themes & UI**
    - `WallpaperView.swift` — Top-level theme router & Classic Split wallpaper composition
    - `LyricsStageView.swift` — CoreText/CoreAnimation progressive blur, feathered karaoke wipe, & active word anchors
    - `LyricEffectsEngine.swift` — Pooled CoreAnimation particle, spotlight aura, & aurora ribbon effects engine
    - `LiveOSThemeView.swift` — Live OS Widgets frosted desktop stage, Dynamic Island, Siri banner, & notification engine
    - `LiveOSWidgets.swift` & `LiveOSExtendedWidgets.swift` — All 115 contextual Live OS widget views
    - `KineticEditDirector.swift` — Off-main-thread Apple-commercial storyboard & beat-cut choreographer
    - `KineticEditThemeView.swift` — 12 smooth 60fps Apple-commercial motion-graphic scenes
    - `TerminalThemeView.swift` — Album-tinted fake macOS Terminal (character-by-character typing) & Preview windows
    - `SettingsWindowView.swift` — Native macOS System Settings UI with live 16:10 style preview cards
    - `MenuBarView.swift` — Compact menu bar popover with playback controls, quick settings, & updater banner
