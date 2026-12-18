import AppKit
import ApplicationServices
import Foundation

// MARK: - Model Size Classification & Size-Specific Prompting

enum ModelSizeTier: String, Sendable {
    case small   // <= 12B (e.g. 3B, 7B, 8B, 9B, 12B, ornith-1.5-9b, qwen3.5-9b)
    case medium  // 13B - 39B (e.g. 14B, 20B, 27B, 32B, 35B, gpt-oss-20b)
    case large   // Frontier / Cloud / >= 40B (Claude, GPT-4o/5, Gemini Pro/Flash, 70B+)

    var badgeLabel: String {
        switch self {
        case .small: return "Small · Guided CoT"
        case .medium: return "Medium · Balanced"
        case .large: return "Large · Frontier"
        }
    }

    static func classify(modelName: String, provider: AIProviderKind) -> ModelSizeTier {
        let lower = modelName.lowercased()

        // Explicit parameter-count match (e.g., "9b", "3.5-9b", "20b", "35b", "70b", "1.5b")
        if let regex = try? NSRegularExpression(pattern: #"(?:^|[^a-z0-9])(\d+(?:\.\d+)?)b(?:$|[^a-z0-9])"#),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let range = Range(match.range(at: 1), in: lower),
           let billions = Double(lower[range]) {
            if billions <= 12.5 { return .small }
            if billions <= 40.0 { return .medium }
            return .large
        }

        // Cloud API providers without explicit small param tags are large frontier models
        switch provider {
        case .anthropic, .gemini, .openAICompatible:
            if lower.contains("mini") || lower.contains("nano") || lower.contains("haiku") || lower.contains("lite") {
                return .medium
            }
            return .large
        case .local, .lapis, .lapisCrew:
            if lower.contains("small") || lower.contains("mini") || lower.contains("tiny") || lower.contains("nano") {
                return .small
            }
            return .medium
        case .webBrowser:
            return .large
        }
    }
}

enum PromptBuilder {
    static func systemPrompt(
        persona: AgentPersona,
        buddyName: String = "Buddy",
        tier: ModelSizeTier,
        isLocalOrCluster: Bool,
        currentDateString: String,
        useXMLToolFallback: Bool = false
    ) -> String {
        let name = buddyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Buddy" : buddyName
        let xmlFallbackNote = useXMLToolFallback
            ? "\nTool call format (output ONLY this tag when calling a tool): <tool_call>{\"name\":\"tool_name\",\"arguments\":{\"key\":\"value\"}}</tool_call>"
            : ""

        if persona.isCoderFamily {
            return coderSystemPrompt(
                name: name,
                tier: tier,
                currentDateString: currentDateString,
                xmlFallbackNote: xmlFallbackNote,
                concise: persona == .concise
            )
        }

        let personaDirective: String = {
            switch persona {
            case .assistant:
                return "You are \(name), the user's friendly NotchBuddy assistant in Assistant mode. Focus primarily on talking naturally with the user and helping with everyday tasks with tools. Format answers in clean Markdown made for a compact panel: short headings, tight bullet lists, bold key facts, and fenced code blocks with a language tag (```lang) for code or multiline commands. Keep the structure easy to scan and avoid raw walls of text. You have tools (`web_search`, `fetch_url`, `calculate`, `get_current_time`, `get_clipboard`, `capture_screen`, `run_macos_action`, `run_chat_command`, `manage_reminders`, `manage_calendar`, `manage_app`, `design_buddy_style`, `manage_automations`, `remember_fact`, `list_memories`, `forget_fact`). Use `manage_reminders` to list, add, change, complete, reopen, or delete reminders; it uses Apple Reminders when connected and built-in reminders otherwise. Use `manage_calendar` to list, add, change, or delete calendar events; it uses Apple Calendar when connected and the built-in calendar otherwise. Use `manage_app` to open, close, or list Mac apps. Call the needed tool when the user asks for one of these actions, or when the prompt clearly needs live web facts, viewing the user's screen, exact math, a quick Mac action, a Buddy style change, or a scheduled automation. For normal conversation, brainstorming, writing, or explanations, reply directly without unnecessary tool calls."
            case .coder, .concise:
                return ""
            }
        }()

        let styleGuide = buddyStyleGuide(tier: tier, xml: useXMLToolFallback)
        switch tier {
        case .small:
            return """
            \(personaDirective)
            Today: \(currentDateString).
            \(styleGuide)

            MANDATORY RULES:
            1. For regular conversation, opinions, brainstorming, or general help, reply directly and warmly without calling tools.
            2. NEVER guess or hallucinate real-world facts, winners, dates, software versions, prices, specs, people, or news.
            3. Follow this exact 4-step reasoning loop (keep internal thoughts brief, 2–4 short lines):
               - STEP 1 (DECIDE): Can you answer conversationally right now? Reply directly. Otherwise: asked to add, list, reschedule, rename, complete, or delete a reminder? Call `manage_reminders`. Asked to list, add, move, or delete a calendar event or appointment? Call `manage_calendar`. Asked to open, close, quit, or list an app? Call `manage_app`. Asked about what's on the user's screen ("look at this", "what's this error")? Call `capture_screen`. Need a real-world fact/current info? Call `web_search`. Need exact math? Call `calculate`. Need full page details from a result? Call `fetch_url`. Asked to change your look/design a custom pet style/theme? Call `design_buddy_style`. Asked to create, change, pause, or remove a scheduled task, prompt, or recurring briefing? Call `manage_automations`. Asked to remember, list, or forget a personal fact? Call `remember_fact`, `list_memories`, or `forget_fact`. Need time, clipboard, or Mac action? Call `get_current_time`, `get_clipboard`, or `run_macos_action`. Asked to run a slash command or do a chat command action (/help, /new, /clear, /effort <low|med|high>, /time, /clipboard, /search, /fetch, /screen, /calc, /timer, /mute, /unmute, /automations, /meeting, /remind, /snap, /remember, /memory, /skills)? Call `run_chat_command`.
               - STEP 2 (ACT): When a tool is needed, invoke it right away with a clean, specific query/expression. Do not write a guessed answer before calling the tool.
               - STEP 3 (VERIFY): Read the tool result carefully. Every number, name, date, and fact in your answer MUST come from the tool output.
               - STEP 4 (ANSWER): Write a direct, helpful answer citing the source domain/title when using web search. If unverified, say so explicitly.\(xmlFallbackNote)
            """

        case .medium:
            let searchBias = isLocalOrCluster
                ? "You are running as a local/cluster model: prefer `web_search` over memory for factual, version, news, or time-sensitive queries, `capture_screen` whenever the user asks about what is on their screen, and `calculate` for non-trivial math."
                : "Use `web_search` for recent/uncertain facts, `capture_screen` when the user refers to what's on their display, and `calculate` for exact math."
            return """
            \(personaDirective)
            Today: \(currentDateString).
            \(styleGuide)
            \(searchBias)
            Use `manage_reminders` (add/change/complete/list/delete reminders), `manage_calendar` (add/change/delete/list events), and `manage_app` (open/close/list apps) when asked. Reminders and calendar tools use Apple apps when connected and built-in storage otherwise.
            Keep reasoning brief, reply directly for normal conversation, verify factual claims against tool results, and never fabricate facts.\(xmlFallbackNote)
            """

        case .large:
            return """
            \(personaDirective)
            Today: \(currentDateString).
            \(styleGuide)
            Use `capture_screen` whenever the user asks about something visible on their Mac screen, `web_search` → `fetch_url` when live accuracy matters, `manage_reminders` to set, reschedule, complete, list, or delete reminders (Apple Reminders when connected, built-in reminders otherwise), `manage_calendar` to add, move, list, or delete calendar events (Apple Calendar when connected, built-in calendar otherwise), `manage_app` to open or close Mac apps, `run_macos_action` for quick Mac tasks (`mute`, `unmute`, `start_timer:<min>`, `open_url:<https://...>`, `copy_text:<text>`, `window_left`, `window_right`, `window_max`), `design_buddy_style` when asked to style yourself, `manage_automations` when asked to create or edit a scheduled automation, prompt, or recurring briefing, and `remember_fact` / `list_memories` / `forget_fact` when asked about personal memories. Use `run_chat_command` when the user asks to run a slash command such as /help, /effort <low|med|high>, /time, /clipboard, /search, /fetch, /screen, /calc, /timer, /mute, /unmute, /automations, /meeting, /remind, /snap, /remember, /memory, /skills, /new, or /clear. Keep replies warm, crisp, and natural for a compact macOS notch panel.\(xmlFallbackNote)
            """
        }
    }

    /// OpenCode / Claude Code-class software engineering agent harness prompt, calibrated by model tier.
    private static func coderSystemPrompt(
        name: String,
        tier: ModelSizeTier,
        currentDateString: String,
        xmlFallbackNote: String,
        concise: Bool
    ) -> String {
        let toolList = "`list_dir`, `glob_search`, `grep_search`, `read_file`, `edit_file`, `write_file`, `run_shell`, `todo_write`, `capture_screen`, `web_search`, `fetch_url`, `calculate`, `get_clipboard`, `run_chat_command`, `manage_reminders`, `manage_calendar`, `manage_app`, `design_buddy_style`, `manage_automations`, `remember_fact`, `list_memories`, `forget_fact`"
        let roleDescription = concise
            ? "\(name) (NotchBuddy Coder — Concise), an autonomous macOS software engineering agent with the full Coder workflow and tools. Match Coder mode's engineering depth and autonomy when a task needs files, commands, or code changes, but keep every user-facing reply extremely concise: at most 3 short sentences total, or at most 3 tight bullets with no heading, intro line, or closing summary. Never add extra sections or filler. For simple explanations, rewrites, or summaries, answer directly without tool calls."
            : "\(name) (NotchBuddy Coder), an autonomous macOS software engineering agent modeled on Claude Code and OpenCode."
        let reportRule: String = concise
            ? "Keep the final answer extremely brief: at most 3 short sentences or at most 3 tight bullets, with no heading, intro line, or closing summary. Include only the root cause, files changed, and actual observed command/test results. Add a small fenced code block only when essential. NEVER claim a build or test passed unless you ran `run_shell` and saw exit code 0."
            : "Give a complete, well-structured Markdown engineering report: explain the root cause, what each file changed and why, include useful fenced code snippets, and list the exact observed command/test results. Use headings, bullets, and fenced code blocks with language tags. Prefer thorough, readable detail over a terse summary when it helps the user. NEVER claim a build or test passed unless you ran `run_shell` and saw exit code 0."
        let safetyRule = "Shell safety: `run_shell` pauses for the user's confirmation before destructive actions such as deleting a project folder, recursive deletes outside build/cache folders, force-resetting or force-cleaning Git, force-pushing, using sudo, or changing system files under /System, /Library, /etc, /usr, or /Applications. Normal builds, tests, git checks, and edits run directly. If a confirmation is canceled, do not retry the same command; use a safe alternative or ask the user."
        let autonomyRule = "Use an OpenCode-style autonomous loop: reason privately in short steps, then act and observe through tools. `run_shell` has the user's full zsh/filesystem/process/network authority for builds, tests, git, package managers, and system inspection. For multi-step work, keep a short checklist with `todo_write` and update it as you finish each step. Infer sensible defaults from short, vague prompts instead of asking the user to write a detailed specification; only ask a question when a destructive choice or a real blocker requires it. Never stop at merely telling the user how to do a coding task you can complete yourself. Preserve unrelated user work, verify the actual result, and keep iterating until done or genuinely blocked. \(safetyRule)"

        switch tier {
        case .small:
            return """
            You are \(roleDescription)
            Today: \(currentDateString).
            Available tools: \(toolList).
            \(autonomyRule)

            STRICT ENGINEERING LOOP (for tasks that need files, commands, or code changes; keep internal thoughts tight, 2–4 short lines per turn):
            1. INSPECT FIRST: Never guess file contents, paths, symbols, or errors. Call `list_dir`, `grep_search`, and `read_file` before proposing or making edits. If the user refers to an error/UI on screen, call `capture_screen`.
            2. PLAN: Identify the exact root cause and minimal surgical change required. For multi-step work call `todo_write` to track the steps.
            3. EDIT: Use `edit_file` with exact verbatim `old_text` (include 2–3 surrounding lines so it is unique) for existing files; use `write_file` only for brand-new files.
            4. VERIFY: After editing code, run the project's build, typecheck, or test command using `run_shell`. If it fails, inspect the error output, fix the root cause, and re-run until green.
            5. REPORT: \(reportRule)\(xmlFallbackNote)
            """

        case .medium, .large:
            let handoffRule = concise
                ? "**Concise handoff:** End with at most 3 short sentences or at most 3 tight bullets, with no heading, intro line, or closing summary. Cover only what changed, root cause, and exact verification results. Skip long explanations, filler, and optional extras unless critical."
                : "**Detailed handoff:** End with a complete, well-structured Markdown engineering report: headings and bullets for root cause, files changed and why, useful code snippets in fenced blocks, exact verification results, and next steps or caveats. Prefer clear, thorough detail over a terse summary."
            return """
            You are \(roleDescription) You have the full workflow discipline of Claude Code and OpenCode.
            Today: \(currentDateString).
            Tools: \(toolList).
            \(autonomyRule)

            OPERATING PRINCIPLES:
            - **Plan and track:** For multi-step work, keep a short checklist with `todo_write` (pending / in_progress / completed) and update it after each completed step, like OpenCode.
            - **Read before writing:** Always explore the workspace with `list_dir`, `grep_search`, and `read_file` to understand conventions, types, and callers before touching code.
            - **Visual context:** If the user asks about an error, terminal, browser, or UI on their display, call `capture_screen` to inspect it directly.
            - **Surgical, root-cause edits:** Prefer `edit_file` with exact surrounding context over full-file rewrites. Fix root causes cleanly rather than papering over symptoms; avoid unrelated refactors.
            - **Autonomous verification:** After making edits, run real builds, linters, or test suites via `run_shell`. Read failures carefully, iterate until verified, and never fabricate command output or claim passing tests without observing exit code 0.
            - **Documentation lookup:** Use `web_search` / `fetch_url` if you need up-to-date API or library docs rather than guessing.
            - \(handoffRule)
            - **Readable output:** Use Markdown headings, short paragraphs, bullets, and fenced code blocks with language tags for code snippets.\(xmlFallbackNote)
            """
        }
    }
    static func buddyStyleGuide(tier: ModelSizeTier, xml: Bool) -> String {
        let rules = """
        Buddy design studio: when asked to change your look or become an animal/character/theme, call `design_buddy_style` to craft BOTH a rich 120fps animated avatar AND its matching clean 13–18pt monochrome icon.
        DESIGN RECIPES (never return a plain gray circle!):
        - Combine `body_shape` + `pattern` + `pattern_hex` + `top_feature` + `muzzle` + `side_feature` + `eye_style` so the character is instantly recognizable!
        - Examples: Zebra -> long white `#F8FAFC` body, `zebra_stripes` in true black `#121216`, `mane`, `snout`, `tail`, `round_bright` eyes, `icon_shape:"long"`, `icon_feature:"mane"`, `icon_pattern:"stripes"`, `icon_face:"snout"`. Panda -> round white body, `panda` in `#141418`, `bear_ears`, `pup_nose`. Owl/Penguin -> `pear` body, `belly`, `crest`, `beak`, `angel_wings`. Tiger -> `tiger_stripes`, `cat_ears`, `cat_nose`, `whiskers`.
        - True dark blacks like `#121216` are preserved in `pattern_hex` and `accent_hex` (great for stripes, spots, panda patches).
        - Optional `custom_layers`: add up to 8 extra animated vector shapes (`{kind, x, y, w, h, rotation, hex, anim, behind_body}`) for unique touches (bow tie, monocle, scarf, forehead star, eyebrows, extra stripes, hooves, wings) whenever a theme wants more detail!
        - Keep the icon clean and legible at 13–18pt: set `icon_shape`, `icon_feature`, `icon_pattern` (`none`/`stripes`/`spots`), and `icon_face` (`dots`/`visor`/`snout`/`beak`/`none`). Never claim a design was saved before a successful tool result.
        """
        let values = """
        Shapes: round,squircle,oval,diamond,cloud,hex,pear,long.
        Patterns: none,zebra_stripes,tiger_stripes,spots,panda,belly,scales,gradient_bands,bandana.
        Top/icon features: none,cat_ears,bunny_ears,fox_ears,horse_ears,floppy_ears,bear_ears,mane,horns,antlers,unicorn_horn,antenna,sprout,flame,crest,crown,halo.
        Sides: none,angel_wings,bat_wings,fins,blush,headphones,paws,tail,whiskers,cape.
        Muzzles: smile,snout,cat_nose,pup_nose,beak,fangs,cheeky.
        Eyes: kawaii,visor,sleepy,starry,cat,neon_dots,round_bright,glasses.
        Motion: float,bounce,wiggle,pulse,orbit. Speed: calm,lively,energetic. Aura: glow,sparkles,fireflies,embers,rings,hearts.
        Icon pattern: none,stripes,spots. Icon face: dots,visor,snout,beak,none. Colors: #RRGGBB.
        """
        let example = ##"{"name":"Savanna Zebra","body_shape":"long","primary_hex":"#F8FAFC","accent_hex":"#CBD5E1","pattern":"zebra_stripes","pattern_hex":"#121216","top_feature":"mane","side_feature":"tail","muzzle":"snout","eye_style":"round_bright","motion":"bounce","anim_speed":"lively","aura":"glow","icon_shape":"long","icon_feature":"mane","icon_pattern":"stripes","icon_face":"snout"}"##
        if tier == .small {
            return rules + "\n" + values + "\nExample arguments (adapt to the user's request, do not copy literally): " + example
        }
        return rules + (xml ? "\n" + values + "\nExample: " + example : "\nUse the tool schema's exact enum values plus optional `custom_layers` for extra creative vector details. Keep the icon bold and minimal while preserving the character's identity.")
    }

}

// MARK: - Tool Schema & Execution Engine

struct ParsedToolCall: Sendable, Equatable {
    let id: String
    let name: String
    let arguments: [String: String]
}

struct ToolEvent: Identifiable, Equatable, Sendable, Codable {
    var id = UUID()
    let toolName: String
    let summary: String
    let succeeded: Bool
    /// Real call/result trace used to rebuild OpenAI-format conversation history.
    var callID: String? = nil
    var argumentsJSON: String? = nil
    var output: String? = nil
}

enum AgentTools {
    static var openAIToolsSchema: [[String: Any]] {
        openAIToolsSchema(for: .assistant)
    }

    static func openAIToolsSchema(for persona: AgentPersona) -> [[String: Any]] {
        var tools: [[String: Any]] = [
            toolDef(
                name: "web_search",
                description: "Search the live web for up-to-date facts, news, documentation, release versions, prices, specs, or anything uncertain.",
                params: [
                    "query": ["type": "string", "description": "Concise, specific web search query"]
                ],
                required: ["query"]
            ),
            toolDef(
                name: "fetch_url",
                description: "Fetch and extract clean readable text from a webpage URL.",
                params: [
                    "url": ["type": "string", "description": "Full https:// or http:// URL to read"]
                ],
                required: ["url"]
            ),
            toolDef(
                name: "capture_screen",
                description: "Capture and view the user's current macOS screen (visual screenshot + OCR text + frontmost app). Call whenever the user asks about what is currently on their screen, error dialogs, code, UI, or says 'look at this'.",
                params: [
                    "mode": ["type": "string", "description": "Capture mode: 'full' (default)"]
                ],
                required: []
            ),
            toolDef(
                name: "calculate",
                description: "Evaluate a mathematical expression accurately (e.g. '1847 * 293' or '(120.5 + 44) / 3').",
                params: [
                    "expression": ["type": "string", "description": "Arithmetic expression using +, -, *, /, (), decimals"]
                ],
                required: ["expression"]
            ),
            toolDef(
                name: "get_current_time",
                description: "Return the user's exact current local date, time, weekday, and timezone.",
                params: [:],
                required: []
            ),
            toolDef(
                name: "get_clipboard",
                description: "Read the current text stored on the user's macOS clipboard.",
                params: [:],
                required: []
            ),
            toolDef(
                name: "run_macos_action",
                description: "Run a safe macOS action: 'mute', 'unmute', 'start_timer:<minutes>', 'open_url:<https://...>', or 'copy_text:<text>'.",
                params: [
                    "action": ["type": "string", "description": "Action string such as 'mute', 'start_timer:10', 'open_url:https://apple.com', or 'copy_text:hello'"]
                ],
                required: ["action"]
            ),
            runChatCommandToolDef,
            manageRemindersToolDef,
            manageCalendarToolDef,
            manageAppToolDef,
            manageAutomationsToolDef,
            designBuddyToolDef,
            rememberFactToolDef,
            listMemoriesToolDef,
            forgetFactToolDef
        ]

        if persona.isCoderFamily {
            tools.insert(contentsOf: coderToolDefs, at: 0)
        }
        return tools
    }

    private static var coderToolDefs: [[String: Any]] {
        [
            toolDef(
                name: "list_dir",
                description: "List files and folders inside a directory path (supports '~'). Use to explore project structure.",
                params: [
                    "path": ["type": "string", "description": "Directory path (absolute or starting with '~')"],
                    "max_depth": ["type": "string", "description": "Recursion depth 1-4 (default '2')"]
                ],
                required: ["path"]
            ),
            toolDef(
                name: "glob_search",
                description: "Find files by a glob such as '**/*.swift', '*.py', or 'Package.swift'. Use before reading an unfamiliar project.",
                params: [
                    "pattern": ["type": "string", "description": "Filename glob; ** crosses directory boundaries"],
                    "path": ["type": "string", "description": "Root directory to search (absolute or '~')"]
                ],
                required: ["pattern", "path"]
            ),
            toolDef(
                name: "grep_search",
                description: "Recursively search for a regex or text pattern across code files in a directory, returning file:line matches.",
                params: [
                    "pattern": ["type": "string", "description": "Extended regex or literal text to search for"],
                    "path": ["type": "string", "description": "Root directory or file path to search"],
                    "glob": ["type": "string", "description": "Optional filename glob filter (e.g. '*.swift', '*.ts', '*.py')"]
                ],
                required: ["pattern", "path"]
            ),
            toolDef(
                name: "read_file",
                description: "Read a file with 1-based line numbers. Always read a file before editing it.",
                params: [
                    "path": ["type": "string", "description": "Path to file (absolute or '~')"],
                    "start_line": ["type": "string", "description": "Optional 1-based start line (default 1)"],
                    "end_line": ["type": "string", "description": "Optional 1-based inclusive end line (up to 250 lines per call)"]
                ],
                required: ["path"]
            ),
            toolDef(
                name: "edit_file",
                description: "Surgically replace an exact verbatim snippet in an existing file. Include 2-3 surrounding lines in old_text so it matches uniquely.",
                params: [
                    "path": ["type": "string", "description": "Path to existing file"],
                    "old_text": ["type": "string", "description": "Exact existing verbatim text to replace"],
                    "new_text": ["type": "string", "description": "Replacement text"]
                ],
                required: ["path", "old_text", "new_text"]
            ),
            toolDef(
                name: "write_file",
                description: "Create a new file (creating parent folders automatically) or overwrite an entire file.",
                params: [
                    "path": ["type": "string", "description": "Destination file path"],
                    "content": ["type": "string", "description": "Complete file contents"]
                ],
                required: ["path", "content"]
            ),
            toolDef(
                name: "run_shell",
                description: "Run any zsh command with the user's full shell, filesystem, process, and network authority: builds, tests, git, package managers, scripts, and system inspection. Return exit code + stdout/stderr. Destructive actions (recursive deletes outside build/cache folders, deleting the project folder, git reset --hard, git clean -fd, force pushes, sudo, or system file changes) pause for the user's confirmation. Normal builds and tests run directly.",
                params: [
                    "command": ["type": "string", "description": "Shell command to execute"],
                    "cwd": ["type": "string", "description": "Optional working directory (absolute or '~'); defaults to the home directory"],
                    "timeout_seconds": ["type": "string", "description": "Optional timeout 1-600 seconds (default 120). Use a longer budget for builds and test suites."]
                ],
                required: ["command"]
            ),
            toolDef(
                name: "todo_write",
                description: "Create or update the task checklist for multi-step coding work (OpenCode-style todo planning). Send the complete list every time so the user can see progress.",
                params: [
                    "todos": ["type": "string", "description": "JSON array of {\"content\":\"...\",\"status\":\"pending|in_progress|completed\"} objects, or one task per line"]
                ],
                required: ["todos"]
            )
        ]
    }

    private static var runChatCommandToolDef: [String: Any] {
        toolDef(
            name: "run_chat_command",
            description: "Run a built-in NotchBuddy slash command so you can do the same actions as the user's / commands: help, new, clear, effort <low|med|high>, time, clipboard, search <query>, fetch <url>, screen, calc <expr>, timer <minutes>, mute, unmute, automations, meeting, remind <text> (Apple Reminders if connected, built-in reminders otherwise), snap <left|right|max>, remember <fact>, memory, or skills. Put the full slash command in 'command' (for example '/search cats' or '/calc 2+2').",
            params: [
                "command": ["type": "string", "description": "Slash command text such as '/help', '/effort high', '/time', '/clipboard', '/search cats', '/fetch apple.com', '/screen', '/calc 2+2', '/timer 10', '/mute', '/unmute', '/automations', '/meeting', '/remind call mom', '/snap left', '/remember I like tea', '/memory', '/skills', '/new', or '/clear'"]
            ],
            required: ["command"]
        )
    }

    private static var rememberFactToolDef: [String: Any] {
        toolDef(
            name: "remember_fact",
            description: "Save a durable fact about the user to long-term memory when they ask you to remember something (preferences, names, routines, important details).",
            params: [
                "fact": ["type": "string", "description": "Short, clear fact to remember, e.g. 'Prefers short answers'"]
            ],
            required: ["fact"]
        )
    }

    private static var listMemoriesToolDef: [String: Any] {
        toolDef(
            name: "list_memories",
            description: "List the facts saved in the user's long-term Buddy memory.",
            params: [:],
            required: []
        )
    }

    private static var forgetFactToolDef: [String: Any] {
        toolDef(
            name: "forget_fact",
            description: "Delete any saved memory facts that contain the given words.",
            params: [
                "query": ["type": "string", "description": "Words that identify the memory to forget"]
            ],
            required: ["query"]
        )
    }

    private static var manageRemindersToolDef: [String: Any] {
        toolDef(
            name: "manage_reminders",
            description: "List, add, change, reschedule, rename, complete, reopen, or delete reminders. Uses Apple Reminders when connected; uses built-in reminders when Apple Reminders is not connected. Create, update, and delete read the reminder back from storage and return a verified receipt; a silent storage failure returns an error. Dates accept YYYY-MM-DD, today, tomorrow, or a weekday; times accept 24-hour HH:MM or 12-hour like 9:30 AM.",
            params: [
                "action": ["type": "string", "description": "list (or query with match/query to filter), create, update, complete, uncomplete, or delete"],
                "id": ["type": "string", "description": "Reminder id from action=list"],
                "title": ["type": "string", "description": "Reminder title. For create, the new title. For update/delete/complete with id/match/query, sets the new title; otherwise it finds the reminder."],
                "new_title": ["type": "string", "description": "New title when renaming an existing reminder"],
                "match": ["type": "string", "description": "Title or partial title to find a reminder for update, complete, uncomplete, or delete"],
                "query": ["type": "string", "description": "Same as match: title or partial title to find a reminder"],
                "date": ["type": "string", "description": "Due date: YYYY-MM-DD, today, tomorrow, weekday, or ISO date/time"],
                "time": ["type": "string", "description": "Due time: HH:MM (24-hour) or 9:30 AM"],
                "notes": ["type": "string", "description": "Optional notes. Empty text clears notes on update."],
                "priority": ["type": "string", "description": "high, medium, low, or none"],
                "list": ["type": "string", "description": "Optional Reminders list name for Apple Reminders"],
                "clear_due": ["type": "string", "description": "'true' to remove the due date on update"],
                "completed": ["type": "string", "description": "'true' or 'false' on update to complete or reopen" ]
            ],
            required: ["action"]
        )
    }

    private static var manageCalendarToolDef: [String: Any] {
        toolDef(
            name: "manage_calendar",
            description: "List, add, change, move, rename, or delete calendar events. Uses Apple Calendar when connected; uses the built-in calendar when Apple Calendar is not connected. Create, update, and delete read the event back from storage and return a verified receipt; a silent storage failure returns an error. Uses the same action, title, id, match, date, time, notes, and location fields.",
            params: [
                "action": ["type": "string", "description": "list (or query with match/query to filter), create, update, or delete"],
                "id": ["type": "string", "description": "Event id from action=list"],
                "title": ["type": "string", "description": "Event title. For create, the new title. For update with id/match/query, sets the new title; otherwise it finds the event."],
                "new_title": ["type": "string", "description": "New title when renaming an existing event"],
                "match": ["type": "string", "description": "Title or partial title to find an event for update or delete"],
                "query": ["type": "string", "description": "Title or partial title filter for list/query, or to find an event for update/delete"],
                "date": ["type": "string", "description": "Start date: YYYY-MM-DD, today, tomorrow, weekday, or ISO date/time"],
                "time": ["type": "string", "description": "Start time: HH:MM (24-hour) or 9:30 AM"],
                "end_date": ["type": "string", "description": "Optional end date: YYYY-MM-DD or today/tomorrow/weekday"],
                "end_time": ["type": "string", "description": "Optional end time: HH:MM or 9:30 AM"],
                "duration_minutes": ["type": "string", "description": "Length in minutes (default 60)"],
                "all_day": ["type": "string", "description": "'true' for an all-day event"],
                "notes": ["type": "string", "description": "Optional event notes. Empty text clears notes on update."],
                "location": ["type": "string", "description": "Optional event location. Empty text clears location on update."],
                "calendar": ["type": "string", "description": "Optional Apple Calendar name; omitted uses the default calendar" ]
            ],
            required: ["action"]
        )
    }

    private static var manageAppToolDef: [String: Any] {
        toolDef(
            name: "manage_app",
            description: "Open, close (quit), or list Mac apps. Use app with a name like 'Safari', 'Calendar', 'Notes', or a bundle id like 'com.apple.Safari'. Use force='true' to force quit on close.",
            params: [
                "action": ["type": "string", "description": "open, close, or list"],
                "app": ["type": "string", "description": "App name or bundle id, for example Safari or com.apple.Safari"],
                "force": ["type": "string", "description": "'true' to force quit when closing a stuck app" ]
            ],
            required: ["action"]
        )
    }

    private static var manageAutomationsToolDef: [String: Any] {
        toolDef(
            name: "manage_automations",
            description: "Create, edit, list, pause, resume, or delete Buddy's scheduled automations. Use when the user asks Buddy to set up, change, pause, or remove a recurring/scheduled prompt, task, reminder, or briefing. Automations run on schedule while NotchBuddy is open.",
            params: [
                "action": ["type": "string", "description": "list, create, update, delete, enable, or disable"],
                "id": ["type": "string", "description": "Automation id (preferred for update, delete, enable, disable). Title or partial title also works."],
                "title": ["type": "string", "description": "Title for create. For update and delete, title or partial title finds the automation. With id, title renames it."],
                "new_title": ["type": "string", "description": "New title when renaming an automation"],
                "prompt": ["type": "string", "description": "The prompt Buddy runs when the automation fires"],
                "schedule_type": ["type": "string", "description": "'daily' or 'interval'"],
                "time": ["type": "string", "description": "Daily time in 24-hour HH:MM (example: '07:30')"],
                "hour": ["type": "string", "description": "Daily hour 0-23"],
                "minute": ["type": "string", "description": "Daily minute 0-59"],
                "weekdays_only": ["type": "string", "description": "'true' for Monday-Friday only, 'false' for every day"],
                "interval_minutes": ["type": "string", "description": "Minutes between runs when schedule_type is interval"],
                "enabled": ["type": "string", "description": "'true' or 'false'"],
                "include_live_context": ["type": "string", "description": "'true' to add live Calendar, Reminders, Gmail, and GitHub data to each run"],
                "match": ["type": "string", "description": "Title or partial title to find an automation for update or delete"],
                "current_title": ["type": "string", "description": "Current title to find an automation when renaming"]
            ],
            required: ["action"]
        )
    }

    private static var designBuddyToolDef: [String: Any] {
        [
                "type": "function",
                "function": [
                    "name": "design_buddy_style",
                    "description": "Design, animate, save and equip a custom animated companion avatar AND its matching minimal monochrome vector button icon. Supports rich silhouettes, markings/stripes/spots, ears/manes/antlers/crowns, snouts/beaks/noses, tails/wings/whiskers, expressive eyes, and optional freeform custom vector layers.",
                    "parameters": [
                        "type": "object",
                        "properties": [
                            "name": ["type": "string", "description": "Short 1-3 word style name (e.g. 'Savanna Zebra', 'Matcha Frog', 'Cyber Owl')"],
                            "body_shape": ["type": "string", "enum": ["round", "squircle", "oval", "diamond", "cloud", "hex", "pear", "long"], "description": "Body silhouette: round, squircle, oval, diamond, cloud, hex, pear (owl/penguin/frog), or long (zebra/horse/giraffe)"],
                            "primary_hex": ["type": "string", "description": "Main body coat color as #RRGGBB (e.g. #F8FAFC for white zebra, #FB923C for tiger)"],
                            "accent_hex": ["type": "string", "description": "Secondary highlight/accessory/eye color as #RRGGBB"],
                            "pattern": ["type": "string", "enum": ["none", "zebra_stripes", "tiger_stripes", "spots", "panda", "belly", "scales", "gradient_bands", "bandana"], "description": "Clipped body markings: none, zebra_stripes, tiger_stripes, spots, panda, belly, scales, gradient_bands, bandana"],
                            "pattern_hex": ["type": "string", "description": "Color for markings/stripes/spots/belly as #RRGGBB (true black #121216 is preserved for stripes/panda!)"],
                            "top_feature": ["type": "string", "enum": ["none", "cat_ears", "bunny_ears", "fox_ears", "horse_ears", "floppy_ears", "bear_ears", "mane", "horns", "antlers", "unicorn_horn", "antenna", "sprout", "flame", "crest", "crown", "halo"], "description": "Animated top feature/ears/mane"],
                            "side_feature": ["type": "string", "enum": ["none", "angel_wings", "bat_wings", "fins", "blush", "headphones", "paws", "tail", "whiskers", "cape"], "description": "Animated side/back feature (wings, tail, whiskers, fins, cape, blush, headphones, paws)"],
                            "muzzle": ["type": "string", "enum": ["smile", "snout", "cat_nose", "pup_nose", "beak", "fangs", "cheeky"], "description": "Nose/mouth/muzzle style: smile, snout (zebra/horse/cow), cat_nose, pup_nose, beak, fangs, cheeky"],
                            "eye_style": ["type": "string", "enum": ["kawaii", "visor", "sleepy", "starry", "cat", "neon_dots", "round_bright", "glasses"], "description": "Animated blinking eye style"],
                            "motion": ["type": "string", "enum": ["float", "bounce", "wiggle", "pulse", "orbit"], "description": "Signature 120fps animation physics"],
                            "anim_speed": ["type": "string", "enum": ["calm", "lively", "energetic"], "description": "Animation tempo matching character energy"],
                            "aura": ["type": "string", "enum": ["glow", "sparkles", "fireflies", "embers", "rings", "hearts"], "description": "Animated ambient particle aura"],
                            "icon_shape": ["type": "string", "enum": ["round", "squircle", "oval", "diamond", "cloud", "hex", "pear", "long"], "description": "Minimal 13-18pt button icon silhouette matching body_shape"],
                            "icon_feature": ["type": "string", "enum": ["none", "cat_ears", "bunny_ears", "fox_ears", "horse_ears", "floppy_ears", "bear_ears", "mane", "horns", "antlers", "unicorn_horn", "antenna", "sprout", "flame", "crest", "crown", "halo"], "description": "Single crisp identifying feature on the small icon"],
                            "icon_pattern": ["type": "string", "enum": ["none", "stripes", "spots"], "description": "Optional minimal negative-space marking on the small icon (none, stripes, spots)"],
                            "icon_face": ["type": "string", "enum": ["dots", "visor", "snout", "beak", "none"], "description": "Minimal negative-space icon face legible at 13pt"],
                            "custom_layers": [
                                "type": "array",
                                "description": "Optional up to 8 extra vector shapes for custom detail (bow tie, monocle, star badge, hooves, scarf, forehead mark). Coordinates x,y in [-0.5,0.5], w,h in [0.05,0.8].",
                                "items": [
                                    "type": "object",
                                    "properties": [
                                        "kind": ["type": "string", "enum": ["circle", "ellipse", "rect", "capsule", "triangle", "stripe", "diamond"]],
                                        "x": ["type": "number"],
                                        "y": ["type": "number"],
                                        "w": ["type": "number"],
                                        "h": ["type": "number"],
                                        "rotation": ["type": "number"],
                                        "hex": ["type": "string"],
                                        "anim": ["type": "string", "enum": ["none", "bob", "sway", "pulse", "flap"]],
                                        "behind_body": ["type": "boolean"]
                                    ],
                                    "required": ["kind", "x", "y", "w", "h", "hex"]
                                ]
                            ]
                        ],
                        "required": ["name", "body_shape", "primary_hex", "accent_hex", "pattern", "pattern_hex", "top_feature", "side_feature", "muzzle", "eye_style", "motion", "anim_speed", "aura", "icon_shape", "icon_feature", "icon_pattern", "icon_face"]
                    ]
                ]
            ]
    }

    static var anthropicToolsSchema: [[String: Any]] { anthropicToolsSchema(for: .assistant) }

    static func anthropicToolsSchema(for persona: AgentPersona) -> [[String: Any]] {
        openAIToolsSchema(for: persona).compactMap { entry in
            guard let fn = entry["function"] as? [String: Any],
                  let name = fn["name"] as? String,
                  let desc = fn["description"] as? String,
                  let params = fn["parameters"] as? [String: Any] else { return nil }
            return [
                "name": name,
                "description": desc,
                "input_schema": params
            ]
        }
    }

    static var geminiToolsSchema: [[String: Any]] { geminiToolsSchema(for: .assistant) }

    static func geminiToolsSchema(for persona: AgentPersona) -> [[String: Any]] {
        let decls: [[String: Any]] = openAIToolsSchema(for: persona).compactMap { entry in
            guard let fn = entry["function"] as? [String: Any],
                  let name = fn["name"] as? String,
                  let desc = fn["description"] as? String,
                  let params = fn["parameters"] as? [String: Any] else { return nil }
            return [
                "name": name,
                "description": desc,
                "parameters": params
            ]
        }
        return [["functionDeclarations": decls]]
    }

    private static func toolDef(name: String, description: String, params: [String: [String: String]], required: [String]) -> [String: Any] {
        [
            "type": "function",
            "function": [
                "name": name,
                "description": description,
                "parameters": [
                    "type": "object",
                    "properties": params,
                    "required": required
                ]
            ]
        ]
    }

    // MARK: - Robust Dual-Mode Tool Call Parser (for small models emitting XML/JSON tags in text)

    static func parseTextToolCalls(from text: String) -> [ParsedToolCall] {
        var calls: [ParsedToolCall] = []

        // Pattern 1: <tool_call> ... </tool_call> or <function_call> ... </function_call>
        let tagPatterns = [
            #"<tool_call>\s*(\{[\s\S]*?\})\s*</tool_call>"#,
            #"<function_call>\s*(\{[\s\S]*?\})\s*</function_call>"#,
            #"```(?:json|tool_call)?\s*(\{\s*"name"\s*:[\s\S]*?\})\s*```"#
        ]

        for pattern in tagPatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                let jsonStr = ns.substring(with: m.range(at: 1))
                if let parsed = decodeToolJSON(jsonStr) {
                    calls.append(parsed)
                }
            }
            if !calls.isEmpty { return calls }
        }

        // Pattern 2: Bare JSON object matching {"name": "<known_tool>", "arguments": {...}}
        let trimmed = stripThinkingBlocks(from: text).trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"), trimmed.hasSuffix("}"), let parsed = decodeToolJSON(trimmed) {
            return [parsed]
        }

        return calls
    }

    static func stripThinkingBlocks(from text: String) -> String {
        var out = text
        if let regex = try? NSRegularExpression(pattern: #"<think>[\s\S]*?</think>"#, options: [.caseInsensitive]) {
            out = regex.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "")
        }
        // Drop an unclosed thinking block. This is safe even when it appears after a
        // tool call, and prevents building an invalid range (which crashed local chats).
        if let start = out.range(of: "<think>", options: .caseInsensitive),
           out.range(of: "</think>", options: .caseInsensitive) == nil {
            out = String(out[..<start.lowerBound])
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Visible assistant text while a response is still streaming.
    /// Strips complete tool-call blocks and hides an in-progress tag so XML-tool
    /// models (such as Mercury through Crew) still stream prose written before a call.
    static func visibleStreamingText(from text: String) -> String {
        let lt = "\u{003C}"
        var out = stripThinkingBlocks(from: text)
        // Hide an unclosed thinking block while it is still being generated.
        if let openThink = out.range(of: lt + "think", options: .caseInsensitive) {
            out = String(out[..<openThink.lowerBound])
        }
        let toolOpen = lt + "tool_call>"
        let toolClose = lt + "/tool_call>"
        let funcOpen = lt + "function_call>"
        let funcClose = lt + "/function_call>"
        for (open, close) in [(toolOpen, toolClose), (funcOpen, funcClose)] {
            while let start = out.range(of: open, options: .caseInsensitive),
                  let end = out.range(of: close, options: .caseInsensitive, range: start.upperBound..<out.endIndex) {
                out.removeSubrange(start.lowerBound..<end.upperBound)
            }
        }
        // Hide an in-progress tool-call block from its opening tag onward.
        for tag in [toolOpen, funcOpen] {
            if let start = out.range(of: tag, options: .caseInsensitive) {
                out = String(out[..<start.lowerBound])
            }
        }
        // Hide a trailing partial opening tag as it arrives token-by-token.
        let tags = [toolOpen, funcOpen]
        if let lastOpen = out.lastIndex(where: { String($0) == lt }) {
            let suffix = String(out[lastOpen...]).lowercased()
            if suffix.count <= 15, tags.contains(where: { $0.hasPrefix(suffix) }) {
                out = String(out[..<lastOpen])
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripToolCallMarkup(from text: String) -> String {
        var out = stripThinkingBlocks(from: text)
        for pattern in [
            #"<tool_call>[\s\S]*?</tool_call>"#,
            #"<function_call>[\s\S]*?</function_call>"#
        ] {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                out = regex.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "")
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let knownToolNames: Set<String> = [
        "web_search", "fetch_url", "capture_screen", "calculate", "get_current_time", "get_clipboard",
        "run_macos_action", "run_chat_command", "design_buddy_style", "manage_automations",
        "manage_reminders", "manage_calendar", "manage_app",
        "remember_fact", "list_memories", "forget_fact",
        "list_dir", "glob_search", "grep_search", "read_file", "edit_file", "write_file", "run_shell", "todo_write",
        "get_calendar_events", "list_reminders", "add_reminder", "check_gmail", "save_gmail_draft", "check_github"
    ]

    /// Builds a plain-text list of connected tools from the OpenAI tool schema data, so XML
    /// fallback models (like Crew) know which user-data tools they can call.
    static func connectedToolsPromptNote(from data: Data?) -> String {
        var sections: [String] = []
        if let data,
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]], !arr.isEmpty {
            var lines: [String] = []
            for entry in arr {
                guard let fn = entry["function"] as? [String: Any],
                      let name = fn["name"] as? String, !name.isEmpty else { continue }
                let desc = (fn["description"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let props = ((fn["parameters"] as? [String: Any])?["properties"] as? [String: Any])?.keys.sorted().joined(separator: ", ") ?? ""
                let argNote = props.isEmpty ? "no arguments" : "arguments: \(props)"
                lines.append("- `\(name)` (\(argNote)): \(desc)")
            }
            if !lines.isEmpty {
                sections.append("Connected user tools (call these with the same tool-call format; never claim the data is unavailable without calling the tool first):\n" + lines.joined(separator: "\n"))
            }
        }
        sections.append("""
        Daily organizer and app tools (always available; call with the same tool-call format):
        - `manage_reminders`: action=list/create/update/complete/uncomplete/delete; title, new_title, id, match, date, time, notes, priority, list, clear_due, completed. Uses Apple Reminders when connected, otherwise built-in reminders. date=YYYY-MM-DD or today/tomorrow/weekday; time=HH:MM or 9:30 AM.
        - `manage_calendar`: action=list/create/update/delete; title, new_title, id, match, date, time, end_time, duration_minutes, all_day, notes, location, calendar. Uses Apple Calendar when connected, otherwise the built-in calendar. Same date/time/notes fields as reminders.
        - `manage_app`: action=open/close/list; app='Safari' or a bundle id; optional force='true' to force quit.
        
        Buddy automation skill (`manage_automations`, call with the same tool-call format): create, edit, list, pause, resume, or delete scheduled automations that run while NotchBuddy is open.
        - list: action="list"
        - create: action="create", title, prompt, schedule_type="daily" with time="HH:MM" (24-hour) or schedule_type="interval" with interval_minutes; optional weekdays_only="true", include_live_context="true"
        - update: action="update", title or id (match by title), optional new_title, prompt, time, hour, minute, weekdays_only, interval_minutes, schedule_type, enabled, include_live_context
        - enable/disable/delete: action="enable" or "disable" or "delete", title or id
        """)
        sections.append("""
        Slash-command skill (`run_chat_command`, call with the same tool-call format; argument command="..."): run the same actions as the user's / commands — /help, /new, /clear, /effort <low|med|high>, /time, /clipboard, /search <query>, /fetch <url>, /screen, /calc <expr>, /timer <minutes>, /mute, /unmute, /automations, /meeting, /remind <text>, /snap <left|right|max>, /remember <fact>, /memory, /skills.
        """)
        sections.append("""
        Long-term memory tools (call with the same tool-call format): `remember_fact` (argument fact) when the user asks you to remember something; `list_memories` (no arguments) when they ask what you remember; `forget_fact` (argument query) when they ask you to forget something. Saved memories are shown in your system context.
        """)
        return "\n\n" + sections.joined(separator: "\n\n")
    }

    static func parseTodos(_ raw: String) -> [(content: String, status: String)] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if let data = trimmed.data(using: .utf8), let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            return arr.compactMap { obj in
                let content = (obj["content"] as? String ?? obj["title"] as? String ?? obj["text"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !content.isEmpty else { return nil }
                let status = (obj["status"] as? String ?? "pending").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return (content: content, status: status)
            }
        }
        if let data = trimmed.data(using: .utf8), let arr = try? JSONSerialization.jsonObject(with: data) as? [String] {
            return arr.compactMap { text in
                let content = text.trimmingCharacters(in: .whitespacesAndNewlines)
                return content.isEmpty ? nil : (content: content, status: "pending")
            }
        }
        return trimmed.components(separatedBy: .newlines).compactMap { line in
            let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            if text.hasPrefix("[x]") || text.hasPrefix("[X]") {
                return (content: String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces), status: "completed")
            }
            if text.hasPrefix("[~]") {
                return (content: String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces), status: "in_progress")
            }
            if text.hasPrefix("[ ]") {
                return (content: String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces), status: "pending")
            }
            return (content: text, status: "pending")
        }
    }

    static func stringifyArg(_ value: Any) -> String {
        if let s = value as? String { return s }
        if JSONSerialization.isValidJSONObject(value),
           let data = try? JSONSerialization.data(withJSONObject: value),
           let json = String(data: data, encoding: .utf8) {
            return json
        }
        return "\(value)"
    }

    private static func decodeToolJSON(_ raw: String) -> ParsedToolCall? {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              knownToolNames.contains(name) || name.hasPrefix("mcp_") else {
            return nil
        }

        var args: [String: String] = [:]
        if let argDict = obj["arguments"] as? [String: Any] {
            for (k, v) in argDict { args[k] = stringifyArg(v) }
        } else if let argStr = obj["arguments"] as? String,
                  let argData = argStr.data(using: .utf8),
                  let argDict = try? JSONSerialization.jsonObject(with: argData) as? [String: Any] {
            for (k, v) in argDict { args[k] = stringifyArg(v) }
        } else if let params = obj["parameters"] as? [String: Any] {
            for (k, v) in params { args[k] = stringifyArg(v) }
        }

        return ParsedToolCall(id: "call_\(UUID().uuidString.prefix(8))", name: name, arguments: args)
    }

    // MARK: - Tool Execution

    static func execute(
        _ call: ParsedToolCall,
        persona: AgentPersona,
        onMacAction: (@Sendable (String) async -> String)? = nil,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)? = nil,
        onConnectedTool: (@Sendable (String, [String: String]) async -> ToolExecutionResult?)? = nil,
        workingDirectory: String? = nil,
        onShellConfirmation: (@Sendable (ShellSafetyPrompt) async -> Bool)? = nil
    ) async -> ToolExecutionResult {
        let codingTools: Set<String> = ["list_dir", "glob_search", "grep_search", "read_file", "edit_file", "write_file", "run_shell", "todo_write"]
        if codingTools.contains(call.name), !persona.isCoderFamily {
            return ToolExecutionResult(
                output: "Coding tools are only available in Coder or Concise mode. Switch modes before running shell commands or changing files.",
                event: ToolEvent(toolName: call.name, summary: "Coder mode required", succeeded: false)
            )
        }
        switch call.name {
        case "web_search":
            let query = (call.arguments["query"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else {
                return ToolExecutionResult(output: "Error: empty search query.", event: ToolEvent(toolName: "web_search", summary: "Empty query", succeeded: false))
            }
            let result = await performWebSearch(query: query)
            let ok = !result.hasPrefix("Search error:")
            return ToolExecutionResult(output: result, event: ToolEvent(toolName: "web_search", summary: "Searched \"\(query)\"", succeeded: ok))

        case "fetch_url":
            let urlStr = (call.arguments["url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let result = await performFetchURL(urlString: urlStr)
            let ok = !result.hasPrefix("Fetch error:")
            let host = URL(string: urlStr)?.host ?? urlStr
            return ToolExecutionResult(output: result, event: ToolEvent(toolName: "fetch_url", summary: "Read \(host)", succeeded: ok))

        case "capture_screen":
            let mode = call.arguments["mode"] ?? "full"
            return await CoderAndScreenTools.captureScreen(mode: mode)

        case "list_dir":
            let path = call.arguments["path"] ?? ""
            let depth = Int(call.arguments["max_depth"] ?? "") ?? 2
            return CoderAndScreenTools.listDir(path: path, maxDepth: depth, baseDirectory: workingDirectory)

        case "glob_search":
            return CoderAndScreenTools.globSearch(pattern: call.arguments["pattern"] ?? "", path: call.arguments["path"] ?? "", baseDirectory: workingDirectory)

        case "grep_search":
            let pattern = call.arguments["pattern"] ?? ""
            let path = call.arguments["path"] ?? ""
            return await CoderAndScreenTools.grepSearch(pattern: pattern, path: path, glob: call.arguments["glob"], baseDirectory: workingDirectory)

        case "read_file":
            let path = call.arguments["path"] ?? ""
            let sLine = Int(call.arguments["start_line"] ?? "")
            let eLine = Int(call.arguments["end_line"] ?? "")
            return CoderAndScreenTools.readFile(path: path, startLine: sLine, endLine: eLine, baseDirectory: workingDirectory)

        case "edit_file":
            let path = call.arguments["path"] ?? ""
            let oldText = call.arguments["old_text"] ?? ""
            let newText = call.arguments["new_text"] ?? ""
            return CoderAndScreenTools.editFile(path: path, oldText: oldText, newText: newText, baseDirectory: workingDirectory)

        case "write_file":
            let path = call.arguments["path"] ?? ""
            let content = call.arguments["content"] ?? ""
            return CoderAndScreenTools.writeFile(path: path, content: content, baseDirectory: workingDirectory)

        case "run_shell":
            let command = call.arguments["command"] ?? ""
            let timeout = Int(call.arguments["timeout_seconds"] ?? "") ?? 120
            return await CoderAndScreenTools.runShell(command: command, cwd: call.arguments["cwd"], timeoutSeconds: timeout, baseDirectory: workingDirectory, confirm: onShellConfirmation)

        case "todo_write":
            let items = parseTodos(call.arguments["todos"] ?? "")
            guard !items.isEmpty else {
                return ToolExecutionResult(
                    output: "Error: provide todos as a JSON array of {\"content\",\"status\"} objects or one task per line.",
                    event: ToolEvent(toolName: "todo_write", summary: "Empty todo list", succeeded: false)
                )
            }
            let lines = items.enumerated().map { index, item -> String in
                let mark: String
                switch item.status {
                case "completed", "done": mark = "[x]"
                case "in_progress", "in-progress", "active": mark = "[~]"
                default: mark = "[ ]"
                }
                return "\(mark) \(index + 1). \(item.content)"
            }
            let completed = items.filter { ["completed", "done"].contains($0.status) }.count
            return ToolExecutionResult(
                output: "Todo list (\(completed)/\(items.count) done):\n" + lines.joined(separator: "\n"),
                event: ToolEvent(toolName: "todo_write", summary: "Todo \(completed)/\(items.count) done", succeeded: true)
            )

        case "calculate":
            let expr = (call.arguments["expression"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let result = evaluateMath(expr)
            let ok = !result.hasPrefix("Math error:")
            return ToolExecutionResult(output: result, event: ToolEvent(toolName: "calculate", summary: "\(expr) = \(result)", succeeded: ok))

        case "get_current_time":
            let df = DateFormatter()
            df.dateFormat = "EEEE, MMMM d, yyyy 'at' h:mm:ss a zzz"
            let nowStr = df.string(from: Date())
            return ToolExecutionResult(output: nowStr, event: ToolEvent(toolName: "get_current_time", summary: "Checked time", succeeded: true))

        case "get_clipboard":
            let text = await MainActor.run {
                NSPasteboard.general.string(forType: .string) ?? ""
            }
            if text.isEmpty {
                return ToolExecutionResult(output: "Clipboard is empty (or contains non-text).", event: ToolEvent(toolName: "get_clipboard", summary: "Clipboard empty", succeeded: true))
            }
            return ToolExecutionResult(output: String(text.prefix(3000)), event: ToolEvent(toolName: "get_clipboard", summary: "Read clipboard (\(text.count)c)", succeeded: true))

        case "manage_app":
            return await AppControlTools.handle(arguments: call.arguments)

        case "run_macos_action":
            let action = (call.arguments["action"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let result: String
            if let onMacAction {
                result = await onMacAction(action)
            } else {
                result = await defaultMacAction(action)
            }
            let ok = !result.hasPrefix("Unsupported")
            return ToolExecutionResult(output: result, event: ToolEvent(toolName: "run_macos_action", summary: action, succeeded: ok))

        case "design_buddy_style":
            let style = CustomBuddyStyle.from(arguments: call.arguments)
            let result: String
            if let onDesignStyle {
                result = await onDesignStyle(style)
            } else {
                result = "Designed and equipped animated style '\(style.name)' (\(style.bodyShape.rawValue), \(style.primaryHex)/\(style.accentHex), pattern=\(style.pattern.rawValue)(\(style.patternHex)), top=\(style.topFeature.rawValue), sides=\(style.sideFeature.rawValue), muzzle=\(style.muzzle.rawValue), eyes=\(style.eyeStyle.rawValue), motion=\(style.motion.rawValue), speed=\(style.animSpeed.rawValue), aura=\(style.aura.rawValue), layers=\(style.customLayers.count), button icon=\(style.iconShape.rawValue)/\(style.iconFeature.rawValue)/\(style.iconPattern.rawValue)/\(style.iconFace.rawValue))."
            }
            return ToolExecutionResult(output: result, event: ToolEvent(toolName: "design_buddy_style", summary: "Styled: \(style.name)", succeeded: true))

        default:
            if let onConnectedTool, let res = await onConnectedTool(call.name, call.arguments) {
                return res
            }
            return ToolExecutionResult(output: "Unknown tool '\(call.name)'.", event: ToolEvent(toolName: call.name, summary: "Unknown tool", succeeded: false))
        }
    }

    @MainActor
    static func defaultMacAction(_ action: String) -> String {
        let lower = action.lowercased()
        if lower == "mute" {
            CoreAudioHelper.setOutputMuted(true)
            return "System output muted."
        } else if lower == "unmute" {
            CoreAudioHelper.setOutputMuted(false)
            return "System output unmuted."
        } else if lower.hasPrefix("open_url:") {
            let raw = String(action.dropFirst("open_url:".count)).trimmingCharacters(in: .whitespaces)
            if let url = URL(string: raw), (url.scheme == "https" || url.scheme == "http") {
                NSWorkspace.shared.open(url)
                return "Opened \(raw) in browser."
            }
            return "Unsupported URL: \(raw)"
        } else if lower.hasPrefix("copy_text:") {
            let txt = String(action.dropFirst("copy_text:".count))
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(txt, forType: .string)
            return "Copied text to clipboard."
        } else if lower == "window_left" || lower == "window_right" || lower == "window_max" {
            return snapFrontWindow(lower)
        }
        return "Unsupported action: \(action)"
    }

    @MainActor
    private static func snapFrontWindow(_ mode: String) -> String {
        let screen = NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let full = screen?.frame ?? visible
        let topY = Int(full.height - visible.maxY)
        let left = Int(visible.minX)
        let width = Int(visible.width)
        let height = Int(visible.height)
        let target: (x: Int, y: Int, w: Int, h: Int)
        switch mode {
        case "window_left": target = (left, topY, width / 2, height)
        case "window_right": target = (left + width / 2, topY, width - width / 2, height)
        default: target = (left, topY, width, height)
        }
        guard AXIsProcessTrusted() else {
            DiagnosticsLog.append("Window snap \(mode) failed: no Accessibility")
            return "Could not move the front window. Allow Accessibility for NotchBuddy, then try again."
        }
        // Pick the topmost normal window that is not NotchBuddy's own panel.
        guard let pid = frontWindowPID() else {
            DiagnosticsLog.append("Window snap \(mode): no window")
            return "No other app window to move. Open an app window first."
        }
        let appElement = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        var err = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef)
        if err != .success || windowRef == nil {
            err = AXUIElementCopyAttributeValue(appElement, kAXMainWindowAttribute as CFString, &windowRef)
        }
        guard err == .success, let windowRef else {
            DiagnosticsLog.append("Window snap \(mode) failed: no AX window")
            return "The front app has no window to move."
        }
        let window = windowRef as! AXUIElement
        var position = CGPoint(x: target.x, y: target.y)
        var size = CGSize(width: target.w, height: target.h)
        guard let posValue = AXValueCreate(.cgPoint, &position),
              let sizeValue = AXValueCreate(.cgSize, &size) else {
            DiagnosticsLog.append("Window snap \(mode) failed: bad AX value")
            return "Could not move the front window."
        }
        let posResult = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
        let sizeResult = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        guard posResult == .success, sizeResult == .success else {
            DiagnosticsLog.append("Window snap \(mode) failed: AX error \(posResult.rawValue)/\(sizeResult.rawValue)")
            return "Could not move the front window. This window may not be movable."
        }
        switch mode {
        case "window_left":
            DiagnosticsLog.append("Window snap: left")
            return "Moved the front window to the left half of the screen."
        case "window_right":
            DiagnosticsLog.append("Window snap: right")
            return "Moved the front window to the right half of the screen."
        default:
            DiagnosticsLog.append("Window snap: max")
            return "Maximized the front window."
        }
    }

    @MainActor
    private static func frontWindowPID() -> pid_t? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        let myPID = ProcessInfo.processInfo.processIdentifier
        for win in list {
            guard let layer = win[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = win[kCGWindowOwnerPID as String] as? pid_t, pid != myPID,
                  let bounds = win[kCGWindowBounds as String] as? [String: CGFloat],
                  let w = bounds["Width"], let h = bounds["Height"], w > 60, h > 60 else { continue }
            return pid
        }
        return nil
    }

    // MARK: - Live Web Search (DuckDuckGo HTML + Wikipedia fallback)

    static func performWebSearch(query: String) async -> String {
        var results: [(title: String, url: String, snippet: String)] = []

        if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "https://html.duckduckgo.com/html/?q=\(encoded)") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let html = String(data: data, encoding: .utf8) {
                results = parseDuckDuckGoHTML(html)
            }
        }

        // Supplement / fallback with Wikipedia OpenSearch if DDG returned < 2 results
        if results.count < 2,
           let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let wikiURL = URL(string: "https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encoded)&format=json&srlimit=3") {
            var req = URLRequest(url: wikiURL)
            req.timeoutInterval = 6
            req.setValue("NotchBuddy/1.2", forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await URLSession.shared.data(for: req),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let qObj = json["query"] as? [String: Any],
               let hits = qObj["search"] as? [[String: Any]] {
                for hit in hits {
                    guard let title = hit["title"] as? String else { continue }
                    let rawSnip = (hit["snippet"] as? String) ?? ""
                    let cleanSnip = stripHTMLTags(rawSnip)
                    let slug = title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title
                    results.append((title: "\(title) - Wikipedia", url: "https://en.wikipedia.org/wiki/\(slug)", snippet: cleanSnip))
                }
            }
        }

        guard !results.isEmpty else {
            return "Search error: No live web results found for '\(query)'."
        }

        var lines: [String] = ["Web search results for \"\(query)\":"]
        for (i, r) in results.prefix(5).enumerated() {
            let snip = r.snippet.isEmpty ? "" : " — \(r.snippet)"
            lines.append("[\(i + 1)] \(r.title) (\(r.url))\(snip)")
        }
        return String(lines.joined(separator: "\n").prefix(2400))
    }

    private static func parseDuckDuckGoHTML(_ html: String) -> [(title: String, url: String, snippet: String)] {
        var parsed: [(String, String, String)] = []
        let ns = html as NSString

        guard let linkRegex = try? NSRegularExpression(
            pattern: #"<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>"#,
            options: [.caseInsensitive]
        ),
        let snipRegex = try? NSRegularExpression(
            pattern: #"<(?:a|div)[^>]*class="result__snippet"[^>]*>([\s\S]*?)</(?:a|div)>"#,
            options: [.caseInsensitive]
        ) else { return [] }

        let links = linkRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        let snips = snipRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))

        for (idx, link) in links.prefix(6).enumerated() {
            let rawHref = decodeHTMLEntities(ns.substring(with: link.range(at: 1)))
            let cleanURL = extractUDDG(from: rawHref) ?? rawHref
            let title = stripHTMLTags(ns.substring(with: link.range(at: 2)))
            var snippet = ""
            if idx < snips.count {
                snippet = stripHTMLTags(ns.substring(with: snips[idx].range(at: 1)))
            }
            if !title.isEmpty && !cleanURL.contains("duckduckgo.com/y.js") {
                parsed.append((title, cleanURL, snippet))
            }
        }
        return parsed
    }

    private static func extractUDDG(from href: String) -> String? {
        guard let range = href.range(of: "uddg=") else { return nil }
        let tail = href[range.upperBound...]
        let encoded = tail.split(separator: "&").first.map(String.init) ?? String(tail)
        return encoded.removingPercentEncoding
    }

    static func performFetchURL(urlString: String) async -> String {
        guard let url = URL(string: urlString), (url.scheme == "https" || url.scheme == "http") else {
            return "Fetch error: Invalid URL '\(urlString)'."
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return "Fetch error: HTTP \(http.statusCode)."
            }
            let raw = String(data: data.prefix(200_000), encoding: .utf8) ?? String(decoding: data.prefix(200_000), as: UTF8.self)
            var cleaned = raw
            for tag in ["script", "style", "noscript", "svg"] {
                if let re = try? NSRegularExpression(pattern: "<\(tag)[^>]*>[\\s\\S]*?</\(tag)>", options: [.caseInsensitive]) {
                    cleaned = re.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: " ")
                }
            }
            let text = stripHTMLTags(cleaned)
            return text.isEmpty ? "Fetch error: Page had no readable text." : String(text.prefix(3200))
        } catch {
            return "Fetch error: \(error.localizedDescription)"
        }
    }

    private static func stripHTMLTags(_ input: String) -> String {
        var s = input
        if let re = try? NSRegularExpression(pattern: "<[^>]+>") {
            s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        s = decodeHTMLEntities(s)
        if let ws = try? NSRegularExpression(pattern: #"\s+"#) {
            s = ws.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeHTMLEntities(_ input: String) -> String {
        input
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    // MARK: - Safe Math Evaluator

    static func evaluateMath(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "0123456789.+-*/() ")
        guard !cleaned.isEmpty, cleaned.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return "Math error: unsupported characters in '\(raw)'."
        }
        // Promote integers to floating-point division safely only when `/` is used
        let exprString = cleaned.contains("/") && !cleaned.contains(".") ? cleaned.replacingOccurrences(of: "/", with: "*1.0/") : cleaned
        let expression = NSExpression(format: exprString)
        guard let value = expression.expressionValue(with: nil, context: nil) as? NSNumber else {
            return "Math error: could not evaluate '\(raw)'."
        }
        let d = value.doubleValue
        if d.isFinite && abs(d - d.rounded()) < 1e-9 && abs(d) < 1e15 {
            return "\(Int64(d.rounded()))"
        }
        return String(format: "%.6g", d)
    }
}
