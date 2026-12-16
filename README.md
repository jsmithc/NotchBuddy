# NotchBuddy

A customizable native macOS mod for notched MacBooks that turns the camera notch into a sleek floating workspace. Slide your cursor behind the notch (or press **`⌥ Space`**) to open it, and move off the window to tuck it back away.

## Features

- **Home Dashboard:** Four customizable quick actions and a Buddy quick chat. Every quick conversation becomes its own saved Buddy chat. Playback appears on the right when no quick chat is active.
- **Live System HUDs:** Smooth animated volume and display brightness HUD bars right in the collapsed notch wings whenever you adjust volume or brightness.
- **Rich Tiled Clipboard History (`⌥⇧V`):** 2-column tiled card grid capturing both **text/links/code** and **images/screenshots** with thumbnails, 1-click **Copy** buttons, pinning, live search, and **drag-and-drop** straight out of any tile.
- **Files (Drop Folders + Apple Vision Actions + Cache):**
  - **Drop To Folders:** Customizable drop targets (`Downloads`, `Documents`, `Desktop`, `Trash`, plus any custom folder via `+`) to move or trash files instantly.
  - **Smart Vision Actions:** On-device Apple Vision drop zones for **OCR Text** (copies extracted text to clipboard), **Remove BG** (transparent PNG straight into Cache), and **To PNG**.
  - **File Cache:** In-memory quick shelf (up to 256 MB) to drag files out anywhere, drop onto folders/actions, copy, or AirDrop.
- **Smarter Audio & Live Wings:** Spotify, Apple Music, and browser media (YouTube / SoundCloud) awareness with real album artwork, scrubbable timeline, instant `CoreAudio` volume/mic mute, **1-click Audio Output Device Switcher** (AirPods ↔ Speakers ↔ External), and optional **RAM / CPU / Power telemetry** wings.
- **Buddy (Customizable Animated Pet + Streaming AI + Tool Calling + Web Search):**
  - **Animated Notch Pets + Self-Designing Skill:** Pick from 5 built-in animated companions (**Pip** Orb, **Mochi** Cat, **Biscuit** Pup, **Bloop** Spirit, **Byte** Bot) or ask your Buddy to **design and animate its own custom style** via the built-in `design_buddy_style` skill (e.g., *"Be a neon cyberpunk fox"* or *"Turn into a sleepy cloud angel"*). Saved custom styles appear in your **Style** gallery with full animations, custom names, accessories, interactive petting, reactive moods, and collapsed-wing peeking.
  - **Tool Calling & Live Web Search (All API Modes):** Every API mode (`Local`, `Lapis`, `OpenAI`, `Claude`, `Gemini`) has live zero-key `web_search`, `fetch_url`, `calculate`, `get_current_time`, `get_clipboard`, and safe macOS actions (`mute`, `unmute`, `start_timer:<min>`, `open_url`, `copy_text`).
  - **Model-Size-Specific Prompting:** Automatically classifies model size (`Small ≤12B`, `Medium 13–39B`, `Large / Frontier`) — giving small local models a compact, battle-tested 4-step Chain-of-Reasoning + strict anti-hallucination prompt (verified live on `ornith-1.5-9b-64k`), while giving large frontier models a sleek autonomous prompt.
  - **Local model discovery:** Finds running servers on custom ports and installed GGUF/MLX/Safetensors files in hidden stores, user-selected folders, and connected disks. GGUF models start on demand with llama.cpp. Ornith 1.5 9B was verified at 32K context and over 15 tokens/sec on this Mac. Other formats connect through their compatible server.
  - **Browser Mode (No API Key):** Connect directly to your signed-in **ChatGPT**, **Claude**, or **Gemini** browser session—or use **Connect in Browser** + **Paste Key** for API mode.
  - **Automatic Buddy routing:** Crew online with automatic model routing based on speed and reliability; Local offline or when Crew cannot be reached. Manual provider/model choices remain available. Interrupted Crew requests retain recovery references and are never silently replayed locally.
  - **Companion design:** Refined built-in avatars and matching notch glyphs. AI-designed styles save a matching vector button icon, with size-specific prompting and automatic icon derivation for older or incomplete designs.
  - **Media artwork and wings:** Independently sized wings keep 12pt content padding and physical-notch alignment; Music album artwork and YouTube branding/thumbnails are shared by Home, Audio, and the right wing.
  - **Consistent Standard layout:** All Standard-mode pages use Home’s 234pt height.
  - **Lapis accounts:** Browser device linking, authenticated catalogs, and a separate Crew provider. The server controls account access. OpenAI browser account linking and individual API-key connections are available in Accounts.
- **Chat that does more (v2.2.4):** Slash commands in home quick chat (inline) and full Buddy chat (popup). Use Tab to complete the first option, arrows to choose, and Enter to send what you typed. The `run_chat_command` tool lets Buddy run the same actions. Long-term Buddy memory (`/remember`, `/memory`), opt-in proactive pills (meeting soon, reminder due, low battery), optional spoken replies, a command palette (`⌥⇧P`), and more Mac coverage (`/meeting`, `/remind`, `/snap`, `/skills`). New **Help & What's New**, **Permissions**, and **Memory** pages in Customize. Diagnostics can be copied or saved for support.
- **Organized settings:** Accounts, Connections, Automations, Appearance, Buddy, Memory, Home, Calendar, Audio, Clipboard, Files, More, Tabs, Wings, Other, Permissions, and Help & What's New have dedicated sidebar panes. System and notch HUDs are mutually exclusive. Icons follow the companion appearance; Keep Awake adds a steaming coffee cup.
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
- **`⌥ ⇧ B`** — Selection quick actions
- **`⌥ ⇧ P`** — Command palette (jump to pages, settings, commands, actions)
- **Hold F5** — Push-to-talk voice chat with Buddy
- **Quick Reopen** — Reopening within 10 seconds resumes your last tab; after 10 seconds returns to **Home**

## Updating

NotchBuddy checks [GitHub Releases](https://github.com/jsmithc/NotchBuddy/releases) automatically on launch and every 6 hours (or manually via **Customize → Check Updates** or the menu bar icon). Click the green **`vX.Y.Z`** pill to download, install, and relaunch in-place.

### Publishing a Release (Maintainers)

```bash
./scripts/publish_release.sh 1.1.0
```

## License

MIT — see [LICENSE](LICENSE).

## Local verification

See [VERIFICATION.md](VERIFICATION.md) for test results, remote-service failures, authentication limits, and diagnostic commands.

### Playback and permission troubleshooting

Open audio streams can be silent. NotchBuddy uses playback metadata, with optional sound-level detection under Customize → Other → Detect sound from other apps. The optional meter needs system-audio permission; samples are never saved or transmitted.

Local builds use an available Apple Development or Developer ID identity for stable permissions. Run build_app.sh with INSTALL=1 to install the canonical /Applications/NotchBuddy.app copy. In Wings settings, Show this copy and Recheck identify the exact app being authorized. Launch-time Accessibility prompts are disabled.
