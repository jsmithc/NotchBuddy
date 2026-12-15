# NotchBuddy

A customizable native macOS mod for notched MacBooks that turns the camera notch into a sleek floating workspace. Slide your cursor behind the notch (or press **`⌥ Space`**) to open it, and move off the window to tuck it back away.

## Features

- **Home Dashboard:** Compact landing view with **4 customizable Quick Action tiles** on the left (`Mute`, `Screenshot`, `Mirror`, `Sleep`, `Keep Awake`, `Dark Mode`, `Hide Desktop`, `Mute Mic`) and a **Live Wing Widget** on the right that expands whatever is active on the dynamic wings (Now Playing audio, active Timer, File Cache, or optional System Telemetry).
- **Live System HUDs:** Smooth animated volume and display brightness HUD bars right in the collapsed notch wings whenever you adjust volume or brightness.
- **Rich Tiled Clipboard History (`⌥⇧V`):** 2-column tiled card grid capturing both **text/links/code** and **images/screenshots** with thumbnails, 1-click **Copy** buttons, pinning, live search, and **drag-and-drop** straight out of any tile.
- **Files (Drop Folders + Apple Vision Actions + Cache):**
  - **Drop To Folders:** Customizable drop targets (`Downloads`, `Documents`, `Desktop`, `Trash`, plus any custom folder via `+`) to move or trash files instantly.
  - **Smart Vision Actions:** On-device Apple Vision drop zones for **OCR Text** (copies extracted text to clipboard), **Remove BG** (transparent PNG straight into Cache), and **To PNG**.
  - **File Cache:** In-memory quick shelf (up to 256 MB) to drag files out anywhere, drop onto folders/actions, copy, or AirDrop.
- **Smarter Audio & Live Wings:** Spotify, Apple Music, and browser media (YouTube / SoundCloud) awareness with real album artwork, scrubbable timeline, instant `CoreAudio` volume/mic mute, **1-click Audio Output Device Switcher** (AirPods ↔ Speakers ↔ External), and optional **RAM / CPU / Power telemetry** wings.
- **Streaming AI Quick Chat + Vision:** Live token-by-token streaming with selectable personas (`Assistant`, `Coder`, `Concise`) and 1-click **Attach Cached File / Screenshot** (Vision supported) for **OpenAI / Ollama / Local LLMs**, **Anthropic Claude**, and **Google Gemini**.
- **More Utilities & Deep Customization:** Persistent **Scratchpad**, **Quick Timer**, toggleable **Quick Mirror**, accent themes, size presets (`Compact` / `Standard` / `Wide`), **Multi-Monitor follow**, **Auto-Hide in Fullscreen**, and **Built-in Auto-Updates**.

## Requirements

- macOS 14 (Sonoma) or later
- MacBook with notch recommended (also works on non-notched and multi-monitor setups)

## Install

### Option 1: One-Line Terminal Install (Recommended)

```bash
curl -fsSL https://raw.githubusercontent.com/jsmithc/NotchBuddy/main/install.sh | bash
```

### Option 2: Homebrew Cask

```bash
brew tap jsmithc/notchbuddy https://github.com/jsmithc/NotchBuddy
brew install --cask notchbuddy
```

### Option 3: DMG or ZIP from GitHub Releases

1. Download **`NotchBuddy-macOS.dmg`** (or **`NotchBuddy-macOS.zip`**) from the [Latest Release](https://github.com/jsmithc/NotchBuddy/releases/latest).
2. Drag **`NotchBuddy.app`** into **`/Applications`**.
3. If macOS blocks the first launch (ad-hoc signed build), run once:
   ```bash
   xattr -dr com.apple.quarantine /Applications/NotchBuddy.app
   ```

### Option 4: Build from Source

```bash
git clone https://github.com/jsmithc/NotchBuddy.git
cd NotchBuddy
./build_app.sh          # add UNIVERSAL=1 BUILD_DMG=1 for universal binary + DMG
open ./NotchBuddy.app
```

## Shortcuts

- **`⌥ Space`** — Toggle NotchBuddy anywhere
- **`⌥ ⇧ V`** — Open directly to Rich Clipboard History
- **Quick Reopen** — Reopening within 10 seconds resumes your last tab; after 10 seconds returns to **Home**

## Updating

NotchBuddy checks [GitHub Releases](https://github.com/jsmithc/NotchBuddy/releases) automatically on launch and every 6 hours (or manually via **Customize → Check Updates** or the menu bar icon). Click the green **`vX.Y.Z`** pill to download, install, and relaunch in-place.

### Publishing a Release (Maintainers)

```bash
./scripts/publish_release.sh 1.1.0
```

## License

MIT — see [LICENSE](LICENSE).
