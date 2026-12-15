# NotchBuddy

A customizable native macOS mod for notched MacBooks that turns the camera notch into a fast, floating workspace. Move your cursor behind the notch to open it, and move off the window to tuck it back away.

## Features

- **Home Dashboard:** Opens by default with 4 Quick Action tiles on the left (`Mute`, `Screenshot`, `Mirror`, `Sleep`) and a **Live Wing Widget** on the right that expands whatever is currently active on the dynamic wings (Now Playing audio, active Timer countdown, or cached Files—plus quick shortcuts when idle).
- **Clipboard History:** Automatically tracks your recent text & link copies (up to 40 items) with live search, 1-click copy, and pinned snippets.
- **Files (Drop Folders + Cache):**
  - **Left side — Drop To Folders:** Drag files directly onto customizable folder drop targets (`Downloads`, `Documents`, `Desktop`, `Trash`, or any custom folder via `+`) to move or trash them instantly.
  - **Right side — File Cache:** Drop files to cache them in memory (up to 256 MB), then drag them out into any app, onto a folder target, copy to clipboard, or share via AirDrop.
- **Audio Control:** View and control currently playing tracks from Spotify and Apple Music, plus a system output volume slider and mute button.
- **AI Agent Quick Chat:** Chat with AI agents right from the notch with selectable personas (`Assistant`, `Coder`, `Concise`), 1-click clipboard attachment, and support for **Ollama / Local OpenAI-compatible servers**, **OpenAI**, **Anthropic**, and **Google Gemini**.
- **More Utilities:** Persistent **Scratchpad**, **Quick Timer** (countdown peeks on the collapsed notch wing), and toggleable **Quick Mirror** (front-camera preview, only active when toggled on).
- **Deeply Customizable:** Accent colors, size presets (`Compact` / `Standard` / `Wide`), show/hide individual tabs, collapsed wing indicators, hover-to-open, and Launch at Login.
- **Built-in Auto-Updates:** Automatically checks [GitHub Releases](https://github.com/jsmithc/NotchBuddy/releases) and installs new versions in-place with one click.

## Requirements

- macOS 14 (Sonoma) or later
- MacBook with notch recommended (also works on non-notched Macs at top-center)

## Install

### Option 1: One-Line Terminal Install (Recommended)

Downloads the latest release, installs to `/Applications/NotchBuddy.app`, and launches it:

```bash
curl -fsSL https://raw.githubusercontent.com/jsmithc/NotchBuddy/main/install.sh | bash
```

### Option 2: Download from GitHub Releases

1. Download **`NotchBuddy-macOS.zip`** from the [Latest Release](https://github.com/jsmithc/NotchBuddy/releases/latest).
2. Unzip and move **`NotchBuddy.app`** to **`/Applications`**.
3. Since NotchBuddy is ad-hoc signed (not notarized with a paid Apple Developer ID), run once if macOS blocks the first launch:
   ```bash
   xattr -dr com.apple.quarantine /Applications/NotchBuddy.app
   ```
4. Open **NotchBuddy** from Applications.

### Option 3: Build from Source

Requires Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/jsmithc/NotchBuddy.git
cd NotchBuddy
./build_app.sh
open ./NotchBuddy.app
```

## Updating

NotchBuddy checks for new GitHub Releases automatically on launch and every 6 hours (or manually via **Customize → Check Updates** or the menu bar icon → **Check for Updates...**). When a new version is available, click the green **`vX.Y.Z`** pill in the notch header to download, install, and relaunch automatically.

### Publishing a New Release (Maintainers)

Run the included release script to build `NotchBuddy-macOS.zip`, tag the commit, and publish a GitHub Release (all installed copies of NotchBuddy will automatically pick up the update):

```bash
./scripts/publish_release.sh 1.0.1
```

## License

MIT — see [LICENSE](LICENSE).
