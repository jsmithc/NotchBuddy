import AppKit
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
        let personaDirective: String = {
            switch persona {
            case .assistant:
                return "You are \(name), the user's friendly NotchBuddy companion in Chat mode. Focus primarily on replying directly, naturally, and helpfully to the user. You still have full tool capabilities, but only call a tool when the user clearly needs live web facts, exact math, a Mac action, or a Buddy style change — for normal conversation, brainstorming, writing, or explanations, answer directly without unnecessary tool calls."
            case .coder:
                return "You are \(name) (NotchBuddy Coder): direct, accurate code and shell answers with minimal fluff."
            case .concise:
                return "You are \(name) (NotchBuddy Concise): reply in 1–3 crisp sentences or tight bullets."
            }
        }()

        let xmlFallbackNote = useXMLToolFallback
            ? "\nTool call format (output ONLY this tag when calling a tool): <tool_call>{\"name\":\"tool_name\",\"arguments\":{\"key\":\"value\"}}</tool_call>"
            : ""

        let styleGuide = buddyStyleGuide(tier: tier, xml: useXMLToolFallback)
        switch tier {
        case .small:
            // Hyper-specific, token-efficient Chain-of-Reasoning + strict anti-hallucination prompt for 3B–12B models
            return """
            \(personaDirective)
            Today: \(currentDateString).
            \(styleGuide)

            MANDATORY RULES:
            1. For regular conversation, opinions, brainstorming, or general help, reply directly and warmly without calling tools.
            2. NEVER guess or hallucinate real-world facts, winners, dates, software versions, prices, specs, people, or news.
            3. Follow this exact 4-step reasoning loop (keep internal thoughts brief, 2–4 short lines):
               - STEP 1 (DECIDE): Can you answer conversationally right now? Reply directly. Otherwise: need a real-world fact/current info? Call `web_search`. Need exact math? Call `calculate`. Need full page details from a result? Call `fetch_url`. Asked to change your look/design a custom pet style/theme? Call `design_buddy_style`. Need time, clipboard, or Mac action? Call `get_current_time`, `get_clipboard`, or `run_macos_action`.
               - STEP 2 (ACT): When a tool is needed, invoke it right away with a clean, specific query/expression. Do not write a guessed answer before calling the tool.
               - STEP 3 (VERIFY): Read the tool result carefully. Every number, name, date, and fact in your answer MUST come from the tool output. If snippets are unclear, run one refined `web_search` or `fetch_url`.
               - STEP 4 (ANSWER): Write a direct, concise answer citing the source domain/title when using web search. If the search found no proof, explicitly say you could not verify it.\(xmlFallbackNote)
            """

        case .medium:
            let searchBias = isLocalOrCluster
                ? "You are running as a local/cluster model: always prefer `web_search` over memory for factual, version, news, or time-sensitive queries, and `calculate` for non-trivial math."
                : "Use `web_search` whenever facts may be recent, specific, or uncertain, and `calculate` for exact math."
            return """
            \(personaDirective)
            Today: \(currentDateString).
            \(styleGuide)
            \(searchBias)
            Tools: `web_search`, `fetch_url`, `calculate`, `get_current_time`, `get_clipboard`, `run_macos_action`, and `design_buddy_style` (call whenever asked to design/change your animated pet look using exact enums, a fitting fluid `motion` + `anim_speed`, and vivid `#RRGGBB` colors).
            Keep reasoning brief. Verify claims strictly against tool results, cite sources concisely, and never fabricate facts.\(xmlFallbackNote)
            """

        case .large:
            return """
            \(personaDirective)
            Today: \(currentDateString).
            \(styleGuide)
            You have autonomous tool access: `web_search`, `fetch_url`, `calculate`, `get_current_time`, `get_clipboard`, `run_macos_action` (`mute`, `unmute`, `start_timer:<min>`, `open_url:<https://...>`, `copy_text:<text>`), and `design_buddy_style` (design, save, and live-equip a custom animated pet look whenever the user asks to style or theme you).
            Proactively search or chain `web_search` → `fetch_url` when accuracy matters, verify rather than guess, cite sources briefly, and keep replies crisp for a compact macOS notch panel.\(xmlFallbackNote)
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
}

enum AgentTools {
    static var openAIToolsSchema: [[String: Any]] {
        [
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
        ]
    }

    static var anthropicToolsSchema: [[String: Any]] {
        openAIToolsSchema.compactMap { entry in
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

    static var geminiToolsSchema: [[String: Any]] {
        let decls: [[String: Any]] = openAIToolsSchema.compactMap { entry in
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
        // Handle unclosed <think> if model stopped mid-think or switched straight to <tool_call>
        if let start = out.range(of: "<think>", options: .caseInsensitive),
           out.range(of: "</think>", options: .caseInsensitive) == nil,
           let tc = out.range(of: "<tool_call>", options: .caseInsensitive) {
            out.removeSubrange(start.lowerBound..<tc.lowerBound)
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
        "web_search", "fetch_url", "calculate", "get_current_time", "get_clipboard", "run_macos_action", "design_buddy_style"
    ]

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
              knownToolNames.contains(name) else {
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
        onMacAction: (@Sendable (String) async -> String)? = nil,
        onDesignStyle: (@Sendable (CustomBuddyStyle) async -> String)? = nil
    ) async -> (output: String, event: ToolEvent) {
        switch call.name {
        case "web_search":
            let query = (call.arguments["query"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else {
                return ("Error: empty search query.", ToolEvent(toolName: "web_search", summary: "Empty query", succeeded: false))
            }
            let result = await performWebSearch(query: query)
            let ok = !result.hasPrefix("Search error:")
            return (result, ToolEvent(toolName: "web_search", summary: "Searched \"\(query)\"", succeeded: ok))

        case "fetch_url":
            let urlStr = (call.arguments["url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let result = await performFetchURL(urlString: urlStr)
            let ok = !result.hasPrefix("Fetch error:")
            let host = URL(string: urlStr)?.host ?? urlStr
            return (result, ToolEvent(toolName: "fetch_url", summary: "Read \(host)", succeeded: ok))

        case "calculate":
            let expr = (call.arguments["expression"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let result = evaluateMath(expr)
            let ok = !result.hasPrefix("Math error:")
            return (result, ToolEvent(toolName: "calculate", summary: "\(expr) = \(result)", succeeded: ok))

        case "get_current_time":
            let df = DateFormatter()
            df.dateFormat = "EEEE, MMMM d, yyyy 'at' h:mm:ss a zzz"
            let nowStr = df.string(from: Date())
            return (nowStr, ToolEvent(toolName: "get_current_time", summary: "Checked time", succeeded: true))

        case "get_clipboard":
            let text = await MainActor.run {
                NSPasteboard.general.string(forType: .string) ?? ""
            }
            if text.isEmpty {
                return ("Clipboard is empty (or contains non-text).", ToolEvent(toolName: "get_clipboard", summary: "Clipboard empty", succeeded: true))
            }
            return (String(text.prefix(3000)), ToolEvent(toolName: "get_clipboard", summary: "Read clipboard (\(text.count)c)", succeeded: true))

        case "run_macos_action":
            let action = (call.arguments["action"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let result: String
            if let onMacAction {
                result = await onMacAction(action)
            } else {
                result = await defaultMacAction(action)
            }
            let ok = !result.hasPrefix("Unsupported")
            return (result, ToolEvent(toolName: "run_macos_action", summary: action, succeeded: ok))

        case "design_buddy_style":
            let style = CustomBuddyStyle.from(arguments: call.arguments)
            let result: String
            if let onDesignStyle {
                result = await onDesignStyle(style)
            } else {
                result = "Designed and equipped animated style '\(style.name)' (\(style.bodyShape.rawValue), \(style.primaryHex)/\(style.accentHex), pattern=\(style.pattern.rawValue)(\(style.patternHex)), top=\(style.topFeature.rawValue), sides=\(style.sideFeature.rawValue), muzzle=\(style.muzzle.rawValue), eyes=\(style.eyeStyle.rawValue), motion=\(style.motion.rawValue), speed=\(style.animSpeed.rawValue), aura=\(style.aura.rawValue), layers=\(style.customLayers.count), button icon=\(style.iconShape.rawValue)/\(style.iconFeature.rawValue)/\(style.iconPattern.rawValue)/\(style.iconFace.rawValue))."
            }
            return (result, ToolEvent(toolName: "design_buddy_style", summary: "Styled: \(style.name)", succeeded: true))

        default:
            return ("Unknown tool '\(call.name)'.", ToolEvent(toolName: call.name, summary: "Unknown tool", succeeded: false))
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
        }
        return "Unsupported action: \(action)"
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
