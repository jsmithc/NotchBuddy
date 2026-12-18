# NotchBuddy 1.6 verification — December 15, 2026

Implemented in the existing checkout, preserving the pre-existing edits.

## Implemented

- Home quick chats create separate saved conversations. Closing a quick chat restores live audio when playing.
- Multiple Buddy conversations, separate drafts, history persistence, cancellation, and a resizable window.
- Separate provider/model menus and provider-specific keys in macOS Keychain. Automatic routing defaults to Crew online with a connected Lapis account, and Local offline. Manual provider selection disables automatic routing.
- Settings sidebar: Accounts, Appearance, Buddy, Home, Wings, Other.
- Companion silhouettes and an animated Keep Awake coffee cup.
- CoreAudio output-process detection, optional Now Playing metadata, and authorized Music/Spotify metadata. Generic audio cards cover apps without track metadata.
- Exclusive system/notch volume and brightness indicators, with macOS fallback when Accessibility interception is unavailable.
- Hidden model directories, GGUF files, Safetensors/MLX stores, mounted disks, custom inference ports, and llama.cpp binaries. Common directories publish before the deeper scan finishes. Inaccessible directories are reported.
- On-demand llama.cpp startup, supported native idle sleep, prompt cache reuse, cancellation, and timed unloading of Buddy-owned processes. External servers are never stopped. Native Ollama requests configure 32K context.
- Loading/waiting status and an indeterminate bar above chat input.
- Lapis browser device linking and authenticated Lapis/Crew catalogs; OpenAI public-client browser sign-in with PKCE and verified OIDC identity; API-key connections.

## Observed checks

Release build and signing passed. The legacy Keychain interaction-control APIs produce deprecation warnings; they are used to prevent background ACL dialogs in ad-hoc signed macOS builds. Saved credentials have an explicit unlock action when a signature change requires authorization.

- Hidden model discovery, symlink deduplication, custom endpoint paths, message persistence round trip, and separate draft restoration passed.
- Concurrent chat isolation passed for native SSE, tool-schema fallback, and Ollama NDJSON fixtures.
- Layouts were reviewed at Compact, Standard, and Wide sizes: all settings panes, Buddy loading, audio, icons, and the separate Buddy window.
- YouTube in the in-app browser and a separate quiet afplay process were detected through CoreAudio. System volume and mute settings were preserved.
- The full scan located Ornith under ~/.local/share/lode-catalyst/models/ornith-ai--Ornith-1.5-9B-GGUF, other GGUF models, an MLX/Safetensors installation, and standalone llama.cpp runtimes.
- The live Ornith server reported 32,768 context tokens. Generation measured 15.3–17.6 tokens/sec across runs. Cold loading measured 13.4–24.7 seconds under test load; reuse of an already-loaded process was below 1 ms.
- An extensionless cache-file path was also loaded successfully, using the GGUF header rather than filename suffix for format detection.
- The final standalone full scan completed in 44.86 seconds with a 21.9 MB peak resident set, finding six model files and three runtimes. Temporary file metadata is released during enumeration.
- Native idle sleep was observed. A subsequent short request returned Ready in 2.05 seconds. Tests stopped only their own model processes.

## Service and verification limits

The signed app authenticated Jack / Ultra and fetched 10 Lapis and 127 Crew catalog entries. The owner account connection reused the user's existing authorized Lapis key because native Safari automation timed out. The browser device-link flow remains implemented for new connections.

Live Lapis inference reached the server but encountered upstream failures:
- Zen: HTTP 503, no healthy route.
- OpenRouter: HTTP 429, daily free-model quota exhausted.
- Tested Crew routes: HTTP 503, official_opencode_harness_required / no_compatible_route.

NotchBuddy surfaces these server errors. Remote services, billing, and access rules were not changed.

OpenAI browser sign-in was implemented against its documented public-client flow but was not completed with a real account. Anthropic API-key access is available. Anthropic organization OAuth requires an app registration and backend; no client credentials were invented and no consumer browser session is presented as an API connection.

Native Music/Safari automation timed out, preventing complete live Apple Music-control and physical media-key testing. Playback detection was verified with YouTube and generic system output; rendered layouts were inspected.

Safetensors/MLX files are discoverable. Automatic process management currently starts GGUF files with llama.cpp; other formats require their compatible server, followed by a scan.

Disk exhaustion required moving generated build output to /Volumes/Jack - Data/NotchBuddy-build and clearing regenerable Clang cache files. Model weights and personal documents were preserved.

## Reproducing

Build with BUILD_SCRATCH_PATH set to /Volumes/Jack - Data/NotchBuddy-build, BUILD_NO_DEBUG_INFO=1, and TMPDIR set to its tmp subdirectory, then run bash ./build_app.sh.

The executable supports --verify-core, --scan-models, --diagnose-audio, --diagnose-lapis, --verify-chats ENDPOINT, --verify-local GGUF LLAMA_SERVER, and --verify-ui OUTPUT_DIRECTORY. Set NOTCHBUDDY_VERIFY=1 for fixture-based chat/UI checks so fixtures are never saved into the user's history.

Visual snapshots and integration fixtures are in /Volumes/Jack - Data/NotchBuddy-build/visual-checks.

## 1.6.1 follow-up: silent audio and Accessibility

Removed the output-engine heuristic: an open CoreAudio output stream no longer marks audio as playing. Known paused players veto stale Now Playing metadata. Generic detection now uses opt-in on-device sound levels from a private CoreAudio tap; it requires system-audio permission and does not save or transmit samples.

The live silent-stream regression passed with afplay holding an output stream open while sending only zero samples. Playback selection, stale metadata, silence expiry, and signal-state tests passed. Live capture permission for the optional meter was not requested automatically.

Builds now use the available Apple development signing identity, retaining a stable designated requirement. The canonical installed copy is /Applications/NotchBuddy.app. Removed automatic launch-time Accessibility prompts and added exact-path, permission status, reveal-copy, and recheck controls.

After the user re-added the canonical app, the GUI process reported trusted=1 and mediaKeyTap=1. Authorization survived a subsequent signed rebuild and restart. Diagnostics read the real GUI process report instead of mistaking terminal authorization for app authorization.


## 1.6.2 follow-up: automatic Crew / Local routing

Automatic mode uses Crew `model=auto`, `profile=interactive`, feature `notchbuddy` and junior-or-higher models. Crew's existing server-side ranking blends first-token latency, failure rate and routing priors. This is a selection policy, not a verified fastest-model benchmark. Offline connections, absent accounts and failed authenticated catalog preflights select the remembered Local model. Provider/model selections can opt out. The routing check is cached for 20 seconds and shares concurrent checks; no model is started by network monitoring.

Request configuration is captured after routing preparation. An interrupted submitted turn is never replayed on Local. Subsequent messages may use Local following a Crew failure. Crew idempotency keys are persisted before submission, with returned request IDs and outcome state in `~/Library/Application Support/NotchBuddy/crew-requests.json`. This file contains no prompts, replies or account keys. Pending responses and incomplete streams remain errors; incomplete tool text is not executed. Exact-model requests omit the Auto-only minimum tier option.

Asynchronous routing verification covers saved Local model/endpoint restoration, online/offline/reconnect transitions, manual changes during checks, credential disconnect/rotation, path changes during a probe and cancellation with another waiter. Crew transport fixtures cover valid Auto/exact requests, truncated tool text, a DONE-only stream, HTTP202, server failures and durable reconciliation records.

Full public Crew audit: 127 configured catalog entries were probed once, with two concurrent requests and a short 18-second request budget. Zero completed useful replies: 4 deadline failures, 7 transport timeouts with initially unknown outcomes, 115 HTTP502 responses, 1 empty stream. This is not evidence that every underlying model is broken: the gateway suffered database locks and a restart during the audit. Its catalog explicitly reports `configured_unverified`; the picker now displays Unverified rather than implying verified availability.

A subsequent Auto probe was reconciled through its receipt: cancelled/caller_disconnected, no output, Command Code route, gateway-local reservation released, cleanup settled, upstream outcome unconfirmed and retry_safe=false. It was not replayed. Retired providers and official-client restrictions were preserved. No remote services, account permissions, billing, model catalog or provider policy were changed in this follow-up.

General server repair validation was blocked by Lapis test admission: only 10GB free on D:. Applicable `/home/jack/AGENTS.md` requires portable/general checks on Lapis. No guard was bypassed, and no server patch was shipped without qualification. All-Crew-model success and a measured fastest successful model remain unverified.


Final 1.6.2 checks: signed release build, routing race tests, Crew transport/unknown-outcome fixtures, concurrent chat isolation, silent-audio regression and diff whitespace checks passed. Rendered and inspected Crew Auto chat plus Crew/Local settings at the supported layouts. Installed and launched `/Applications/NotchBuddy.app`; live GUI PID27324 reported Accessibility=1 and media-key tap=1. Current saved provider/model are Lapis Crew / auto. The updated signed app retained the connected Jack / Ultra account and fetched10 Lapis plus127 Crew catalog entries. These catalog counts are not inference-success claims. The local HTTP fixture was terminated and joined; inspection SSH commands completed or were explicitly terminated and joined. Unknown upstream receipts were retained.


## 1.6.3: companion design, consistent height, playback and wings

Refined all five default companions around shared silhouettes, restrained highlights and simpler faces. Their 13/18/26pt glyphs use the same silhouette proportions. Idle animation now runs at20fps, active moods at30fps, and Reduce Motion pauses continuous animation.

Custom styles now persist icon_shape, icon_feature and icon_face alongside the avatar. All provider tool schemas require the three icon fields. Small models receive a complete example and exact enum guide; medium/large models receive the same design constraints and structured schema, with explicit enum guidance for XML tool fallback. The icon is rendered from vector geometry rather than mapped to a generic preset. Saved styles without icon fields derive an icon from their existing shape/features, and missing or imprecise model fields retain safe fallbacks.

Standard mode uses234pt for every tab, Settings and Mirror. Sidebar spacing was tightened to retain all six sections. Rendered and inspected every Standard page plus default/custom avatar-and-icon contact sheets.

Music's script had a real compile failure: its short variable `st` conflicted with current scripting terminology (-2741). Unique variable names compile successfully with the installed Music dictionary. Optional duration, artist and persistent-ID reads no longer discard playback when a streaming track lacks one field. The user granted Music automation to the canonical app. The live app subsequently reported playing=true/source=Music/title=Taswell, and its right wing showed the actual album cover obtained from Music's artwork data.

Safari previously had no active query in refresh. The new path reads native mute/audio indicators via the existing Accessibility grant, preferring the playing tab's title. It does not infer playback from a YouTube URL or an open CoreAudio stream. Direct legacy MediaRemote polling is skipped on macOS15.4+ where it is restricted. Live Safari YouTube playback produced playing=true/source=Browser in the GUI app. Paused/idle and muted-tab fixtures passed. Music notifications are retained as a bounded fallback rather than immediately overwritten.

Safari JavaScript from Apple Events is disabled on this Mac. Native indicators remain usable; the YouTube icon is the fallback. When Safari permits detail access, actual video/audio elements and Media Session metadata supply title, position and thumbnail. YouTube thumbnail hosts and video identifiers are validated. The app exposes the required Safari setting in playback help instead of silently enabling it.

Left/right wing widths are independent; inactive sides reserve only the notch’s small edge allowance. Every occupied wing has12pt content padding after its curved ear. Asymmetric offsets keep the physical camera notch centered. Music/YouTube artwork uses one shared view in Home, Audio and the right wing; the audio cover remains visible on a paused track. Artwork loads only on track changes, cancels stale results and never starts a player.

Checks: release build/signing; Standard height on all tabs; custom icon schema for all model tiers; legacy style decoding; native playing/paused and Safari idle/muted fixtures; wing camera alignment and no empty opposite wing; validated YouTube artwork URLs; existing audio, routing and Crew-stream regression checks. General live Crew availability limitations from1.6.2 remain unchanged.


Live small-model qualification: the installed Ornith1.5 9B GGUF completed a real design_buddy_style call with the revised guide and schema, producing Mint Sprout and a matching sprout button icon. The end-to-end agent loop made exactly one successful style tool call, then confirmed the design. The owned llama.cpp test server used32768 context and generated its final response at13.68tok/s under the current desktop workload. It was terminated and its command session joined after the test. Medium/large contracts and provider schemas were verified structurally; no paid or unavailable cloud model success is claimed.


Final live source checks used the existing native Safari YouTube player and Music mini-player. Safari's native indicator appeared as `Mute This Tab` plus a tab child titled `mute tab` with description `volume high`; the parser now reads both title and description, preferring the associated tab title. Its regression fixture verifies a YouTube title/service marker from those actual attributes. Safari was returned to its previous tab, and the test video left paused. Music playback remained active as before; the canonical app continued tracking the next actual song (`Beginning 2`), demonstrating track changes as well as initial discovery. The native wing showed real Music album artwork. Safari detail JavaScript was not enabled or bypassed. All owned model/test command sessions have completed.


## 1.6.4: 120fps Buddy animation

Every default and custom avatar, in all moods and sizes, now requests a120Hz TimelineView schedule (1/120-second interval). Reduce Motion still pauses continuous animation, and deterministic fixed-time verification previews remain static. Actual presentation follows the display and macOS scheduling. This supersedes the20fps idle/30fps active schedule introduced in1.6.3.


## 2.2.4: chat commands, memory, palette, and help

New in this build: slash commands in home quick chat (inline suggestions) and full Buddy chat (popup) with Tab/Left/Right/Enter; the `run_chat_command` tool; long-term Buddy memory (`/remember`, `/memory`, and memory tools) with a Memory settings page; opt-in proactive helpers (meeting soon, reminder due, low battery) in Other settings; spoken replies toggle; command palette with `⌥⇧P`; `/meeting`, `/remind`, `/snap`, `/skills`; Home tiles for Last Chat and Help; Help & What's New and Permissions settings pages; diagnostics copy/save and local log; ROADMAP, CONTRIBUTING, issue templates, and `scripts/smoke_test.sh`.

Checks: release build and install as v2.2.4; `scripts/smoke_test.sh` passed `--verify-core`, `--verify-refinements`, `--verify-audio`, and `--verify-routing`, including new checks for the memory store, proactive planner/cooldown, command palette filter, skills help, spoken reply text, new slash commands and Home actions.

Limits: no real API-key live chat or tool-calling test was run in this pass. Window snap and spoken replies need Accessibility/audio permission and were not clicked through in the running app. Notarization still needs an Apple Developer ID and credentials. Published release and lapis.im upload were not changed by this verification.


## 2.3.0: Coder harness, context effort, compact Buddy chat, and crash fixes

New in this build: the Home resume window after closing the notch is 30 seconds; Coder and Concise modes now run an OpenCode-style autonomous tool loop with a broader shell tool (full zsh, configurable 120s default / up to 600s timeout), `glob_search`, longer step budgets, and a final handoff step; Buddy chat moved its session, mode, provider, and model controls into the left sidebar under Buddy, removed the ready/status pill, made the style control a small top-left circle icon, and put New chat plus Expand in one floating pill; Local and Lapis API models now scale context by mode (Coder full, Concise 1/2, Chat 1/4) with `/effort low|med|high|auto` overrides; the local stream parser no longer builds an invalid range when an unclosed `<think>` follows a tool call, and streaming UI updates are throttled and guarded.

Checks: release build passed; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` all passed, including new checks for context budgets, `/effort` slash command, shell execution, and the unclosed-thinking regression. UI snapshots were rendered and reviewed for the Standard Buddy page. Live local-model Coder flow was verified with llama.cpp (Ornith 1.5 9B, 16K server context) on three short prompts: write and run a hello script (2 tool calls), find and fix a wrong `add.py` and verify it (3 tool calls), and add/run a unittest for `add.py` (6 tool calls). The temporary benchmark folder and server were removed after the run.


## 2.3.1: General settings page and Buddy chat spacing

New in this build: Customize now has a **General** page with the current version, update status, Check for updates, Install, automatic update checks, release notes when an update is available, and links to the releases page. The update badge in the top-right wing, the menu bar Check for Updates item, and the command palette ("update") all open General. Update controls were removed from the bottom of Other. The floating New chat / Expand pill now has inner padding and the chat scroll area reserves top space, so the pill no longer covers the first message bubble. Coder mode also gets `todo_write` checklists and `run_shell` rejects a missing or non-directory `cwd`; Local and Lapis context windows are applied only to Local/Lapis requests.

Checks: release build passed; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed, including new checks for the General section, palette "update" search, todo parsing, bad working-directory rejection, stream parsing over every prefix, context-window request fields, and no `num_ctx` on cloud requests. UI snapshots were rendered for all sections and Buddy chat widths, and the General page and pill spacing were reviewed.


## 2.3.2: Buddy chat pill and scroll spacing fix

New in this build: the New chat / Expand pill moved out of the chat overlay into its own compact trailing row at the top of the chat column. This removes the asymmetric inner padding from 2.3.1 and stops messages from scrolling under the pill. The pill has even 4pt/3pt inner padding, centered icons, and a clean capsule outline. The chat ScrollView no longer uses a manual top spacer or implicit sibling spacing, so there is no doubled gap and the conversation starts directly below the pill row. The bottom scroll anchor remains unchanged.

Checks: release build passed; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed. UI snapshots were re-rendered, including new `buddy-chat-Compact.png`, `buddy-chat-Standard.png`, `buddy-chat-Wide.png`, and `buddy-chat-conversation.png` snapshots for reviewing the pill, sidebar, first message, and scrolled conversation.

## 2.3.3: Assistant mode, reminders/calendar/app tools

New in this build: Chat mode is now Assistant mode (old saved "Chat" values still decode). Buddy has new always-available harness tools: `manage_reminders` (list, add, update, complete, uncomplete, delete), `manage_calendar` (list, add, update, delete), and `manage_app` (open, close, list). Reminders and calendar use Apple Reminders/Calendar through EventKit when authorized, and fall back to built-in persisted stores at `~/Library/Application Support/NotchBuddy/built-in-reminders.json` and `built-in-calendar.json` when not connected. Both organizer tools share the same `action`, `id`, `title`, `new_title`, `match`/`query`, `date`, `time`, `notes`, and `end`/`duration_minutes` fields, with natural date/time parsing. Built-in calendar and reminder items show in the Calendar/Reminders tab and Home widgets with compact connect banners. `manage_app` resolves common app names, bundle ids, and paths, refuses to close NotchBuddy itself, and only force-quits when `force=true`.

Checks: release build passed with version 2.3.3; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed on the built app. New checks cover built-in reminders and calendar create/update/complete/reopen/delete/list, persistence and reload, shared date/time fields, all-day events, app list/open/close guards, the Assistant rename, and tool schema/routing. A hidden temporary test app was opened and force-closed through `manage_app` during development (not part of the default verifier because LaunchServices can be slow in a CLI run). UI snapshots were rendered and reviewed, including `v233-assistant-tools.png`, `v233-built-in-calendar.png`, `v233-home-built-in.png`, and Buddy chat widths. Live Apple Reminders/Calendar writes were not run so real user data was not changed; the EventKit path uses the same tested tool arguments and was compiled in the release build.

## 2.3.4: Live Apple organizer verification and Assistant naming audit

New in this build: cleared the remaining stale "Chat" mode-adjacent labels across the app. The mode is Assistant in the picker, sidebar, tool descriptions, settings, palette, empty states, and release notes. Default conversation titles use "New conversation"; old saved "New Chat"/"New chat" titles and "Last Chat" Home action values migrate automatically. Added `--verify-apple-organizers` for real EventKit end-to-end checks and schema assertions for the shared reminder/calendar fields.

Checks: release build passed with version 2.3.4; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed on the installed app. The new schema checks confirm both `manage_reminders` and `manage_calendar` expose `action`, `id`, `title`, `new_title`, `match`, `query`, `date`, `time`, and `notes`, plus each tool's own fields. `--verify-apple-organizers` ran through the signed app with real Apple Reminders and Apple Calendar access (`fullAccess` both): it created a clearly-labeled temporary reminder, listed it, updated its title/date/time/priority/notes, completed and reopened it, listed it again, deleted it, and confirmed it was absent from the list. It created a clearly-labeled temporary calendar event in the default Apple calendar, listed it, updated its title/date/time/end/location/notes, read back the stored fields, listed it again, deleted it, and confirmed it was absent. After cleanup, all 182 Apple reminders and all 31 calendar events in the check window matched the pre-test snapshots exactly (same IDs and fields; no leftovers or duplicates). A direct run without app-bundle TCC attribution (`notDetermined`) confirmed both tools fall back to built-in storage with clear "Built-in" output and pass create/list/delete there. UI snapshots were re-rendered and reviewed for the 2.3.4 build.

## 2.3.5: Real conversation tool history, retries, and organizer follow-ups

New in this build: `ToolEvent` now stores an optional real tool-call trace (`callID`, `argumentsJSON`, `output`), and follow-up chat turns replay those calls as real OpenAI `assistant(tool_calls)` messages plus matching `tool` results instead of text-only summaries. Local/Lapis history is budgeted to the selected context window and compressed before every model call; the newest prior trace keeps real call/result pairs and IDs. A missing-tool-action check retries a tool-capable request that returns no call (once per turn, never after a tool already ran), then reports an error if all retries fail instead of a false completion. `manage_calendar` list/query now accepts `query`/`match` filters for Apple and built-in calendars, and `manage_reminders` accepts `query` as a list alias. Version bumped to 2.3.5.

Checks: release build passed with version 2.3.5; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed. `--verify-refinements` includes trace Codable/legacy decoding, real call/result history replay, context-history trimming, retry classification, and built-in calendar query/list filtering. Live signed-app checks with the real local Ornith model (`Ornith-1.5-9B-Q4_K_M`) passed:
- `--verify-apple-organizers-chat` at the default Assistant 8K context in one chat: the casual compound prompt created a marked Apple reminder and calendar event through real `manage_reminders`/`manage_calendar` calls; the follow-up "actually rename those…" renamed both through real calls; the follow-up "ok delete both of those test items now" deleted both through real calls. Direct EventKit reads after each step confirmed the changes, and the final database snapshot matched the baseline exactly (182 reminders, 31 events; no marked leftovers).
- `--verify-coder-benchmark` at 32K Coder context in one chat: the casual prompts created and ran a hello script, fixed wrong `add.py` and ran a check, and wrote and ran a passing test for `add.py`, all via real local-model tool calls.

The build was then published as 2.3.5 and installed to `/Applications/NotchBuddy.app`; the installed signed universal app was checked again for signature/version/architecture and the verification suites were re-run.

## 2.3.6: Mode-specific context effort scaling

New in this build: context effort now uses a different table per mode for Local and Lapis API models. Assistant uses 8K / 16K / 32K for low / med / high effort. Concise uses 32K / 64K / 100K. Coder uses 32K / 100K / 200K. The saved Maximum context setting now defaults to 200K and offers 32K, 64K, 100K, and 200K. Local GGUF models are capped by their metadata `context_length` and a RAM safety limit: on a 16 GB Mac with a ~5.4 GB model, Coder high is capped to 100K; 24 GB and larger Macs can use 200K when the model supports it. Lapis model names with explicit sizes such as `-64k`, `-128k`, or `-1m` are capped to that size. `/effort low`, `med`, `high`, and `auto` still override the mode default per conversation.

Checks: release build passed with version 2.3.6; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed. New refinement checks cover every mode/effort target, maximum/model caps, Lapis name hints, GGUF `context_length` parsing with a fixture, and the 16 GB / 32 GB local RAM cap. Live local checks on this 16 GB Mac with `Ornith-1.5-9B-Q4_K_M` (`context_length` 262144): 204,800 context failed with a Metal out-of-memory error during decode; 102,400 context loaded in 2.5s and generated at ~17.7 tok/s, matching the earlier 32K speed. The signed app therefore uses 100K for Coder high on this machine. The installed signed universal app was checked for signature/version/architecture, and the existing Apple organizer chat and Coder benchmark flows were re-run to confirm no regression.

## 2.3.7: Per-chat Coder project folder

New in this build: each Coder or Concise chat now has its own project folder pill in the Buddy sidebar. Tap the pill to choose a folder; tap the x or use the right-click menu to switch back to the home folder. File tools (`list_dir`, `glob_search`, `grep_search`, `read_file`, `edit_file`, `write_file`) resolve relative paths against that folder, and `run_shell` starts there when no `cwd` is given. Explicit `cwd`, absolute paths, and `~` still work as before. The chosen folder is saved with the chat, old saved chats decode with no folder, and the Coder system prompt includes the folder path so casual prompts work without repeating it. Version bumped to 2.3.7.

Checks: release build passed with version 2.3.7; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed. New refinement checks cover project-folder relative file write/read/edit, shell default cwd, nested `cwd`, `~` fallback, tool dispatch through `AgentTools.execute`, and `ChatSession` persistence/legacy decoding. Live local Coder benchmark on this 16 GB Mac at 100K context passed in one chat with casual prompts that do not mention any path (`make a tiny script that prints hello and run it`, `fix add.py, it is giving wrong answers, and check it works`, `write a quick test for add.py and run it`), using real `write_file`, `glob_search`, `read_file`, `edit_file`, and `run_shell` calls rooted at the selected project folder. The signed universal app was installed to `/Applications/NotchBuddy.app`, checked for signature/version/architecture, and the verification suites and Coder benchmark were re-run on the installed app.

## 2.3.8: Verified organizer receipts

New in this build: every reminder and calendar create, update or rename, and delete now reads the item back from Apple Reminders, Apple Calendar, or the built-in JSON storage and shows a verified receipt in the tool output and event summary. The receipt reports the persisted title, id, date or range, list or calendar, priority, completion, location, and notes as read back. A silent save or delete failure now returns an error instead of trusting the first tool response; built-in reminder and calendar changes are rolled back when the write or read-back does not match. The `manage_reminders` and `manage_calendar` descriptions explain the verified receipt behavior. Also fixed a shell completion wait that could intermittently stall `run_shell` until timeout. Version bumped to 2.3.8.

Checks: release build passed with version 2.3.8; `--verify-core`, `--verify-refinements` (run twice), `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed. Refinement checks cover built-in reminder and calendar create, rename, and delete receipts; storage write failures that must fail and roll back; and read-back field validation. Live Apple checks on the signed app passed: `--verify-apple-organizers` created, updated, and deleted real Apple Reminders and Apple Calendar items with `Verified receipt (read back from ...)` output and returned the databases to the baseline (182 reminders, 31 events); the casual Apple organizer chat flow passed through real tools. The signed universal app was installed to `/Applications/NotchBuddy.app`, checked for signature/version/architecture, and the verification suites, Apple live organizer checks, and casual Apple organizer chat were re-run on the installed app.

## 2.3.9: Coder shell safety

New in this build: destructive Coder shell commands now pause for an in-chat confirmation card with Cancel and Allow once before they run. The policy detects deleting the project folder, recursive deletes outside temp and common build/cache folders (`.build`, `build`, `dist`, `node_modules`, `target`, `DerivedData`, and similar), `git reset --hard`, `git clean -f`, `git checkout` or `git restore` that discards changes, `git branch -D`, force pushes, `git stash drop/clear`, administrator-level commands, moves of system files, and writes or path changes under `/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/etc`, `/var`, `/Applications`, `/opt`, and `/dev`. It also catches destructive commands inside `bash -c`, `eval`, and `$(...)` command substitutions. System tools such as `diskutil`, `launchctl`, `csrutil`, `nvram`, `pmset`, `spctl`, and `softwareupdate` ask when used to change settings. Normal builds, tests, git checks, and build-cache cleanup run without a prompt. Declining returns a canceled tool result and the model is told not to retry; Stop or Clear cancels a pending card. Root/home wipes and other catastrophic commands stay hard-blocked. The `run_shell` tool description and Coder prompt explain the rule, and the live Coder benchmark declines unexpected destructive prompts instead of hanging.

Checks: release build passed with version 2.3.9; `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed. The new refinement checks verify deny/cancel and allow/run paths for deleting a project subfolder, project-folder deletion, system file writes, administrator commands, command substitution, and the hard block for root; check every destructive-pattern reason and that normal build/test/git/cache-cleanup commands produce no prompt; verify the confirmation controller with allow and cancel; and verify `run_shell` without a confirmation callback refuses destructive actions. The live Coder benchmark passed on the built app: normal hello script, add.py fix, and test creation ran through local-model tools without confirmation prompts. The signed universal app was installed to `/Applications/NotchBuddy.app`, checked for signature/version/architecture, and the static suites, live Coder benchmark, and live Apple organizer chat were re-run on the installed app.

## 2.3.10: Canceled destructive commands stay canceled

New in this build: live inspection of the 2.3.9 confirmation card in the installed app showed the card rendered fully (title, reason, command, folder, Cancel and Allow once), and Cancel stopped the delete. However, the local model immediately retried the same delete and opened a second card. Cancel now records the denied command for the current turn. A same-command retry is declined without a card, the agent loop skips remaining tool calls and makes one final tool-free acknowledgement turn so no retry card can reappear, and the next user message clears the denial so a fresh confirmation can be requested. Anthropic and Gemini loops stop tool execution after a canceled shell command with the same cancellation note. The live benchmark also exposed a false positive: normal test commands with `2>/dev/null` asked for confirmation as a system write. Redirection and write destinations `/dev/null`, `/dev/stdout`, `/dev/stderr`, `/dev/tty`, and `/dev/fd/*` are now allowed as output sinks, while writes to other `/dev` targets still ask first.

Checks: version bumped to 2.3.10 (Meta.swift, build_app.sh, release notes). Release build and signing passed. `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed, including the new same-turn declined-retry check and safe `/dev/null` sink cases. The live Coder benchmark passed on the built app with a clean server start (hello script, add.py fix, add.py test); it also confirmed a normal test command with `2>/dev/null` runs without a confirmation prompt. The signed 2.3.10 app was installed to `/Applications/NotchBuddy.app` and live-checked in the rendered Coder chat: the destructive-delete card showed the title, reason, command, folder, Cancel, and Allow once fully inside the panel; Cancel left the folder intact, closed the card, showed a canceled tool event, and the model acknowledged without retrying; Allow once deleted the scratch folder with exit 0 and the chat continued; `python3 -c "print(2+2)"` ran through `run_shell` with no card and returned 4. The universal release was published at https://github.com/jsmithc/NotchBuddy/releases/tag/v2.3.10, with main and tag v2.3.10 pushed. The published universal app (x86_64 arm64, version 2.3.10, valid signature) is installed at `/Applications/NotchBuddy.app`; `--verify-core`, `--verify-refinements`, `--verify-routing`, and `--verify-crew-transport` passed on the installed universal app.

## 2.3.11: Buddy composer fully visible

Root cause: the Buddy tab still used the fixed Standard 234pt (and Compact 244pt) panel height. After the session, mode, project-folder, provider, and model controls moved into the sidebar under Buddy, the compact sidebar required about 216pt. With the 32pt header, 10pt gap, and 12pt bottom inset, the expanded workspace needed about 270pt. The outer notch frame centered the taller stack and clipped the top header and the bottom composer. The sidebar and floating pill layouts were not changed. Buddy now uses 278pt at Standard, 272pt at Compact, and 288pt at Wide; other tabs keep 234pt Standard height.

Checks: version bumped to 2.3.11 (Meta.swift, build_app.sh, release notes). Refinement checks cover the new Buddy heights at every width preset and unchanged heights for other tabs. `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport` passed on the 2.3.11 build. The live Coder benchmark passed on the built app with a clean server start: hello script, add.py fix, and add.py test all passed through local-model tool calls in one chat. Live checks in the rendered 2.3.11 Coder chat confirmed the header, full sidebar, attach and voice buttons, message field, and send control sit fully inside the panel with a clear bottom margin. Typing and pressing Return sent a message that ran `run_shell` and returned 6. A fresh `rm -rf` scratch-folder request opened the full destructive-command card (title, reason, command, folder, Cancel, Allow once) with the composer still fully visible; Cancel left the scratch folder intact, showed the canceled tool event, and opened no retry card; a separate scratch folder was deleted with exit 0 and the chat continued. The universal release was published at https://github.com/jsmithc/NotchBuddy/releases/tag/v2.3.11, with main and tag v2.3.11 pushed and the Cask updated. The published `NotchBuddy-macOS.zip` was downloaded from that release, verified as version 2.3.11 with a valid signature and `x86_64 arm64` architectures, and installed to `/Applications/NotchBuddy.app`. The installed universal app passed `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and `--verify-crew-transport`, and rendered the Buddy chat with the full composer, attach/voice buttons, send control, and sidebar visible inside the panel.


## 2.3.12: Lag fix (render loops and polling)

Root cause: the animated Buddy pet ran a 120 fps `TimelineView` inside the main notch `NSHostingView`. Every frame forced a full SwiftUI layout of the whole workspace, including every chat message (alignment queries reach through fixed frames). Measured on the committed 2.3.11 build with `sample`/`top` on the real app: Buddy tab ~100% CPU, Home tab ~38%, and ~100% after collapsing (the wing pet was also animated). Main-thread busy share on the Buddy tab for each approach tried: in-tree at 30 fps with `sizingOptions = []` ~99%; nested `NSHostingView` ~99%; child overlay window ~15% (and it lagged behind the panel during animations); Canvas symbol in-tree ~24% (each frame still runs a full window update); all pets static 2%.

Changes: animated pets render each frame off-screen with a reused `ImageRenderer` and set the result as a `CALayer`'s contents at 24 fps (`BuddyPetLayerView`). This skips SwiftUI and AppKit layout entirely: Buddy tab ~6% main-thread busy, Home ~7%, collapsed ~0.4% CPU. Pets animate again everywhere (Home, wings, pickers). The timer stops when the view leaves the window or the window is hidden or occluded, and pets go static while the notch is hidden for a fullscreen app. The equalizer reads the ~13 Hz live audio level itself, so the meter no longer invalidates the whole notch tree. Chat markdown block parsing and inline `AttributedString(markdown:)` results are cached, so streamed tokens no longer re-parse the conversation. Both hosting views use `sizingOptions = []`. Repeating timers run on the main actor directly instead of allocating a `Task` per tick. The HUD poll runs every 0.22s and the accessibility recheck every 5s. Compiled AppleScripts and TCC automation checks are cached, the audio diagnostics TCC checks moved off the main thread (they blocked it for up to ~100 ms whenever the cache expired), and media queries back off. The coding-agent scan caches Codex goals and activity dates. The model scan skips ~/Library, caches, toolchains, and hidden directories in the full-disk pass (known model stores are still scanned first). Also included: Crew requests use the `lapis-ecosystem` project scope (the old `notchbuddy` value was rejected with HTTP 403), with a transport fixture check.

Checks: release build passed. `--verify-core` and `--verify-refinements` passed. Dumped live pet frames from the layer renderer at 2x scale and checked that they match the SwiftUI pet and change from frame to frame.
## 2.4.0: Gmail triage from the notch and a better Morning Brief

Changes: the Gmail tile gets Archive (`UID STORE -X-GM-LABELS (\Inbox)`), Mark read (`UID STORE +FLAGS.SILENT (\Seen)`), and Draft a reply. Sync and reading an email stay read-only (`EXAMINE` + `BODY.PEEK`) and are now keyed by UID. Each write runs only from a tap, opens `SELECT INBOX`, and refuses if `UIDVALIDITY` changed or the UID left the inbox. Nothing sends `EXPUNGE`, `CLOSE`, `COPY`, `MOVE` or `DELETE`. Drafts are `APPEND`ed to the special-use `\Drafts` mailbox with In-Reply-To/References, through the new `save_gmail_draft` tool, and are never sent. New `GmailMIME` handles headers, RFC 2047, multipart/QP/base64 text, and the reply message. The Morning Brief adds weather (Open-Meteo, no key), an opt-in read-aloud, `/brief`, `notchbuddy://brief`, and a sharper default prompt.

Checks: release build passed. `--verify-core`, `--verify-refinements`, `--verify-audio`, `--verify-routing`, and the new `--verify-gmail` passed. `--verify-gmail` runs the IMAP client against a local fake server and asserts the exact commands: sync and read send no write, each triage action sends exactly one, a stale `UIDVALIDITY` or missing UID refuses before any write, and no path expunges. Not yet run: the triage buttons against a real Gmail account and a real Morning Brief in the app UI.

## 2.3.14: Buddy page layout, livelier pets, and new mascots

Changes: the chat list is a `LazyVStack`, so only on-screen messages are built and measured. The expanded workspace lives in its own hosting view (`IsolatedLayoutHost`), so the notch outline spring no longer measures it. The Buddy page uses the same height as the other pages, and the New chat and Expand pill floats over the conversation. Pets gained cursor gaze, idle routines, sleep, and click reactions. Nightnotch, Ember, and Nox are new; saved Unit-02 and Shinji choices migrate to Ember and Nox. Nightnotch is the default when no pet was saved.

Measurements: Home to Buddy, 2 s `sample` at 1 ms, alternating the public 2.3.13 binary and this build, 6 runs each with the same chat loaded. Main-thread busy samples averaged 525 on 2.3.13 and 493 on this build, about 6% less. The remaining work is spread across the spring animation with no single hotspot. Closing was not compared in this A/B.

Checks: release build passed. `--verify-core`, `--verify-refinements`, `--verify-audio`, and `--verify-routing` passed. The pet count check now expects 8, the retired-style migration is covered, and the date parsing check no longer depends on the real date. Reviewed rendered Buddy pages (Standard Coder and Wide) and every pet in six moods. Known cosmetic issue: some limbs (Mochi's tail, Ember's flame, Nightnotch's hand) are cropped at the edge of the pet canvas in some poses.

## 2.3.13: Gmail sync no longer marks mail as read

Root cause: the Gmail sync shelled out to `/usr/bin/curl` with an IMAP URL (`INBOX;MAILINDEX=n;SECTION=HEADER.FIELDS (FROM SUBJECT DATE)`). curl turns that into `FETCH n BODY[HEADER.FIELDS (...)]`, and a non-PEEK `BODY[...]` fetch sets `\Seen` (RFC 3501 6.4.5). Each refresh marked the four newest unread messages read, and the next refresh took the next four, until the whole inbox showed as read in Gmail. curl has no PEEK option, and its custom `-X` commands drop literal data, so curl cannot read headers without changing read state.

Changes: `GmailIMAPClient` is a small Network.framework IMAPS client. It opens INBOX with `EXAMINE` (read-only, so the server may not change flags), counts with `SEARCH UNSEEN`, and fetches the newest four headers in one `FETCH ... BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)]`. It never sends SELECT, STORE, COPY, MOVE, or EXPUNGE. A 12 s watchdog cancels a stalled connection.

Checks: release build passed. Against a local IMAP server that sets `\Seen` on non-PEEK fetches, the old curl fetch dropped a message from `SEARCH UNSEEN` each time; three syncs with the new client kept all 7 messages unread, and the server log showed only LOGIN, EXAMINE, SEARCH UNSEEN, FETCH ... BODY.PEEK, and LOGOUT. Quoted LOGIN escaping, a bad-credentials login against imap.gmail.com (mapped to the App Password message), and an unreachable host (timed out) were also checked.

Also in 2.3.13: Calendar is no longer a permanent tab. It was listed in `permanentTabs` and re-inserted into `nb.enabledTabs` on every launch, so it could not be hidden. Only Home is permanent now; a one-time `nb.migratedCalendarToggleable` migration turns Calendar on once for existing users and then respects their choice.
