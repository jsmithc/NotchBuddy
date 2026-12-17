import AppKit
import Foundation
import Vision

/// Result returned by AgentTools.execute — supports optional JPEG screenshot attachment for Vision-capable models.
struct ToolExecutionResult: Sendable {
    let output: String
    let event: ToolEvent
    let attachedImageJPEG: Data?

    init(output: String, event: ToolEvent, attachedImageJPEG: Data? = nil) {
        self.output = output
        self.event = event
        self.attachedImageJPEG = attachedImageJPEG
    }
}

/// OpenCode / Claude Code-class local coding tools & macOS screen viewing with Vision + OCR fallback.
private final class ShellTermination: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Int32, Never>?
    private var finished = false
    private var status: Int32 = -1
    private var timedOutFlag = false

    var timedOut: Bool {
        lock.lock()
        defer { lock.unlock() }
        return timedOutFlag
    }

    var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    func attach(_ cont: CheckedContinuation<Int32, Never>) {
        lock.lock()
        if finished {
            let value = status
            lock.unlock()
            cont.resume(returning: value)
        } else {
            continuation = cont
            lock.unlock()
        }
    }

    func finish(_ value: Int32) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        status = value
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(returning: value)
    }

    func markTimedOut() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !finished else { return false }
        timedOutFlag = true
        return true
    }
}

struct ShellSafetyPrompt: Sendable, Equatable {
    let command: String
    let reason: String
    let directory: String
}

/// Detects destructive Coder shell commands so the app can ask the user before running them.
/// Normal builds, tests, and inspections return no reason and run directly.
enum ShellSafetyPolicy {
    private static let transientNames: Set<String> = [
        ".build", "build", "dist", "out", "target", "DerivedData", "node_modules",
        ".next", "coverage", ".cache", "__pycache__", ".pytest_cache", "tmp", "temp", ".gradle", ".turbo"
    ]

    private static let protectedRoots: [String] = [
        "/System", "/Library", "/usr", "/bin", "/sbin", "/etc", "/private/etc", "/var", "/private/var", "/Applications", "/opt", "/dev"
    ]

    /// Commands that must never run, even with confirmation.
    static func catastrophicReason(command: String, cwd: String, home: String = NSHomeDirectory()) -> String? {
        let lower = command.lowercased()
        if lower.contains("mkfs.") || lower.contains(":(){:") || lower.contains("shutdown ") || lower.contains("reboot") || lower.contains("diskutil erase") {
            return "catastrophic system command"
        }
        let normalizedHome = normalizePath(home)
        var activeCwd = normalizePath(cwd)
        for tokens in splitSegments(command) {
            var args = tokens
            while let first = args.first, isEnvAssignment(first) { args.removeFirst() }
            guard let raw = args.first else { continue }
            let cmd = ((raw as NSString).lastPathComponent).lowercased()
            let rest = Array(args.dropFirst())
            if cmd == "cd" {
                if let dest = rest.first(where: { !$0.hasPrefix("-") }) {
                    activeCwd = resolve(dest, cwd: activeCwd, home: normalizedHome)
                }
                continue
            }
            guard cmd == "rm" else { continue }
            let recursive = rest.contains { token in
                token == "--recursive" || (token.hasPrefix("-") && !token.hasPrefix("--") && (token.dropFirst().contains("r") || token.dropFirst().contains("R")))
            }
            guard recursive else { continue }
            var afterDoubleDash = false
            for token in rest {
                if token == "--" { afterDoubleDash = true; continue }
                if !afterDoubleDash && token.hasPrefix("-") { continue }
                let target = resolve(token, cwd: activeCwd, home: normalizedHome, stripGlob: true)
                if target == "/" || target == normalizedHome {
                    return "refuses to wipe the filesystem root or home folder"
                }
            }
        }
        return nil
    }

    static func destructiveReason(command: String, cwd: String, projectRoot: String?, home: String = NSHomeDirectory()) -> String? {
        let normalizedRoot = projectRoot.map { normalizePath($0) }
        let normalizedHome = normalizePath(home)
        var activeCwd = normalizePath(cwd)
        var reasons: [String] = []

        func add(_ reason: String) {
            if !reasons.contains(reason) { reasons.append(reason) }
        }

        for inner in commandSubstitutions(command) {
            if let reason = destructiveReason(command: inner, cwd: activeCwd, projectRoot: normalizedRoot, home: normalizedHome) {
                add(reason)
            }
        }

        for tokens in splitSegments(command) {
            var args = tokens
            while let first = args.first, isEnvAssignment(first) { args.removeFirst() }
            while let first = args.first, ["command", "exec", "nohup", "time"].contains(first) {
                args.removeFirst()
                while let first = args.first, first.hasPrefix("-") { args.removeFirst() }
            }
            guard let rawCommand = args.first else { continue }
            let cmd = ((rawCommand as NSString).lastPathComponent).lowercased()
            let rest = Array(args.dropFirst())

            if cmd == "sudo" {
                add("uses sudo, which can change system files or settings")
                continue
            }
            if cmd == "cd" {
                if let dest = rest.first(where: { !$0.hasPrefix("-") }) {
                    activeCwd = resolve(dest, cwd: activeCwd, home: normalizedHome)
                }
                continue
            }
            if ["bash", "sh", "zsh", "dash"].contains(cmd), let flag = rest.firstIndex(of: "-c"), flag + 1 < rest.count {
                if let reason = destructiveReason(command: rest[flag + 1], cwd: activeCwd, projectRoot: normalizedRoot, home: normalizedHome) {
                    add(reason)
                }
                continue
            }
            if cmd == "eval" && !rest.isEmpty {
                if let reason = destructiveReason(command: rest.joined(separator: " "), cwd: activeCwd, projectRoot: normalizedRoot, home: normalizedHome) {
                    add(reason)
                }
                continue
            }
            if cmd == "env" {
                var idx = 0
                while idx < rest.count, rest[idx].hasPrefix("-") || isEnvAssignment(rest[idx]) { idx += 1 }
                if idx < rest.count {
                    let inner = rest[idx]
                    let innerCmd = ((inner as NSString).lastPathComponent).lowercased()
                    if ["rm", "rmdir", "mv", "git", "chmod", "chown", "sudo", "shred"].contains(innerCmd) {
                        if let reason = destructiveReason(command: rest[idx...].joined(separator: " "), cwd: activeCwd, projectRoot: normalizedRoot, home: normalizedHome) {
                            add(reason)
                        }
                    }
                }
                continue
            }
            if cmd == "xargs" {
                if rest.contains(where: { let c = (($0 as NSString).lastPathComponent).lowercased(); return ["rm", "shred", "unlink"].contains(c) }) {
                    add("deletes files through xargs")
                }
                continue
            }

            // Output redirection can overwrite system files.
            if let gt = tokens.firstIndex(where: { $0 == ">" || $0 == ">>" || $0 == "1>" || $0 == "1>>" }), gt + 1 < tokens.count {
                let target = tokens[gt + 1]
                if target != "&" && !target.hasPrefix("&") {
                    let p = resolve(target, cwd: activeCwd, home: normalizedHome, stripGlob: true)
                    if isProtectedSystemPath(p) && !isSafeWriteSink(p) {
                        add("writes to system file or folder \(p)")
                    }
                }
            }

            switch cmd {
            case "rm", "unlink", "shred":
                let flags = rest.filter { $0.hasPrefix("-") && $0 != "--" }
                let recursive = cmd == "shred" || flags.contains { f in
                    f == "--recursive" || (!f.hasPrefix("--") && (f.dropFirst().contains("r") || f.dropFirst().contains("R")))
                }
                var targets: [String] = []
                var afterDoubleDash = false
                for token in rest {
                    if token == "--" { afterDoubleDash = true; continue }
                    if !afterDoubleDash && token.hasPrefix("-") { continue }
                    targets.append(token)
                }
                if targets.isEmpty && recursive { add("recursively deletes files") }
                for target in targets {
                    let hasGlob = target.contains("*") || target.contains("?") || target.contains("[")
                    let p = resolve(target, cwd: activeCwd, home: normalizedHome, stripGlob: hasGlob)
                    if cmd == "rm" && !recursive && !hasGlob {
                        if let root = normalizedRoot, isSameOrAncestor(p, of: root) {
                            add("deletes the project folder \(root)")
                        } else if isProtectedSystemPath(p) || isRootOrHome(p, home: normalizedHome) {
                            add("deletes system file or folder \(p)")
                        }
                        continue
                    }
                    if let root = normalizedRoot, isSameOrAncestor(p, of: root) {
                        add("deletes the project folder \(root)")
                    } else if isRootOrHome(p, home: normalizedHome) {
                        add("recursively deletes \(p)")
                    } else if isProtectedSystemPath(p) {
                        add("deletes system files under \(p)")
                    } else if !isSafeTransientPath(p, projectRoot: normalizedRoot, home: normalizedHome) {
                        add("recursively deletes \(p)")
                    }
                }
            case "rmdir":
                for target in rest where !target.hasPrefix("-") {
                    let p = resolve(target, cwd: activeCwd, home: normalizedHome, stripGlob: true)
                    if let root = normalizedRoot, isSameOrAncestor(p, of: root) {
                        add("deletes the project folder \(root)")
                    } else if isProtectedSystemPath(p) || isRootOrHome(p, home: normalizedHome) {
                        add("deletes system folder \(p)")
                    }
                }
            case "find":
                let deletes = rest.contains("-delete") || rest.contains(where: { $0 == "-exec" || $0 == "-execdir" })
                let execRemoves = rest.contains(where: { let c = (($0 as NSString).lastPathComponent).lowercased(); return ["rm", "shred", "unlink"].contains(c) })
                if rest.contains("-delete") || (deletes && execRemoves) {
                    let start = rest.first(where: { !$0.hasPrefix("-") && $0 != "(" && $0 != "!" }) ?? "."
                    let p = resolve(start, cwd: activeCwd, home: normalizedHome, stripGlob: true)
                    if let root = normalizedRoot, isSameOrAncestor(p, of: root) || root.hasPrefix(p + "/") {
                        add("deletes files under project folder \(root)")
                    } else if isRootOrHome(p, home: normalizedHome) || isProtectedSystemPath(p) {
                        add("deletes files under \(p)")
                    } else if !isSafeTransientPath(p, projectRoot: normalizedRoot, home: normalizedHome) {
                        add("deletes files under \(p)")
                    }
                }
            case "git":
                if let (sub, gitArgs) = gitSubcommand(rest) {
                    let flags = gitArgs.filter { $0.hasPrefix("-") }
                    let shortFlags = flags.filter { !$0.hasPrefix("--") }
                    func hasShort(_ ch: Character) -> Bool { shortFlags.contains { $0.dropFirst().contains(ch) } }
                    func hasLong(_ value: String) -> Bool { flags.contains { $0 == value || $0.hasPrefix(value + "=") } }
                    switch sub {
                    case "reset":
                        if hasLong("--hard") { add("git reset --hard discards uncommitted changes") }
                    case "clean":
                        let dryRun = hasLong("--dry-run") || hasShort("n")
                        if !dryRun && (hasLong("--force") || hasShort("f")) {
                            add("git clean removes untracked files")
                        }
                    case "checkout":
                        if hasLong("--force") || hasShort("f") {
                            add("git checkout --force discards local changes")
                        } else if gitArgs.contains("--") || gitArgs.contains(".") {
                            add("git checkout discards uncommitted changes")
                        }
                    case "restore":
                        let stagedOnly = (hasLong("--staged") || hasShort("S")) && !(hasLong("--worktree") || hasShort("W"))
                        if !stagedOnly { add("git restore discards uncommitted changes") }
                    case "switch":
                        if hasLong("--force") || hasShort("f") || hasLong("--discard-changes") {
                            add("git switch discards local changes")
                        }
                    case "branch":
                        if shortFlags.contains(where: { $0.dropFirst().contains("D") }) || (hasLong("--delete") && (hasLong("--force") || hasShort("f"))) {
                            add("git branch -D force-deletes a branch")
                        }
                    case "push":
                        if hasLong("--force") || hasLong("--force-with-lease") || hasLong("--force-if-includes") || hasShort("f") || gitArgs.contains(where: { $0.hasPrefix("+") && !$0.hasPrefix("++") }) {
                            add("git push --force rewrites remote history")
                        } else if hasLong("--delete") || hasShort("d") {
                            add("git push --delete removes a remote branch")
                        }
                    case "stash":
                        if gitArgs.first == "drop" || gitArgs.first == "clear" {
                            add("git stash \(gitArgs.first ?? "") permanently drops stashed changes")
                        }
                    case "filter-branch", "filter-repo":
                        add("\(sub) rewrites repository history")
                    case "gc":
                        if gitArgs.contains("--prune=now") { add("git gc --prune=now permanently removes unreachable objects") }
                    default:
                        break
                    }
                }
            default:
                break
            }

            // Commands that overwrite or change paths.
            let pathMutators: Set<String> = ["cp", "mv", "install", "tee", "touch", "mkdir", "truncate", "chmod", "chown", "chgrp", "ln", "dd", "sed", "perl", "ruby", "defaults"]
            if pathMutators.contains(cmd) {
                let inPlace = rest.contains { token in
                    token == "--in-place" || (token.hasPrefix("-") && !token.hasPrefix("--") && token.dropFirst().contains("i"))
                }
                let writes = !["sed", "perl", "ruby"].contains(cmd) || inPlace
                if writes {
                    var paths: [String] = []
                    if cmd == "dd" {
                        paths = rest.filter { $0.hasPrefix("of=") }.map { String($0.dropFirst(3)) }
                    } else if ["cp", "mv", "install", "ln"].contains(cmd) {
                        let positional = rest.filter { !$0.hasPrefix("-") }
                        if let dest = positional.last { paths = [dest] }
                        if cmd == "mv", let src = positional.first {
                            let srcPath = resolve(src, cwd: activeCwd, home: normalizedHome, stripGlob: true)
                            if let root = normalizedRoot, isSameOrAncestor(srcPath, of: root) {
                                add("moves the project folder \(root)")
                            } else if isProtectedSystemPath(srcPath) {
                                add("moves system file or folder \(srcPath)")
                            }
                        }
                    } else {
                        paths = rest.filter { !$0.hasPrefix("-") }
                    }
                    for raw in paths {
                        let candidate = raw.contains("=") ? String(raw.split(separator: "=", maxSplits: 1).last ?? "") : raw
                        let p = resolve(candidate, cwd: activeCwd, home: normalizedHome, stripGlob: true)
                        if isProtectedSystemPath(p) && !isSafeWriteSink(p) {
                            add("changes system file or folder \(p)")
                        }
                    }
                }
            }

            // System administration tools.
            switch cmd {
            case "csrutil":
                if ["disable", "enable", "clear"].contains(rest.first ?? "") { add("changes system security settings with csrutil") }
            case "nvram":
                if rest.contains("-d") || rest.contains("-c") || rest.contains(where: { $0.contains("=") }) { add("changes firmware settings with nvram") }
            case "pmset":
                if !rest.contains("-g") && !rest.isEmpty { add("changes power settings with pmset") }
            case "spctl":
                if rest.contains(where: { ["--master-disable", "--add", "--remove", "--disable", "--enable"].contains($0) }) { add("changes Gatekeeper settings with spctl") }
            case "softwareupdate":
                if rest.contains(where: { ["--install", "--fetch", "-i"].contains($0) }) { add("changes system software with softwareupdate") }
            case "launchctl":
                if let first = rest.first, !["list", "print", "version", "help", "blame"].contains(first) {
                    add("changes system services with launchctl")
                }
            case "diskutil":
                if let first = rest.first, !["list", "info", "activity", "verifyVolume", "verifyPermissions"].contains(first) {
                    add("changes disks with diskutil")
                }
            default:
                break
            }
        }
        return reasons.first
    }

    // MARK: - Parsing helpers

    private static func splitSegments(_ command: String) -> [[String]] {
        var segments: [[String]] = []
        var tokens: [String] = []
        var current = ""
        var quote: Character?
        var idx = command.startIndex

        func flushWord() {
            if !current.isEmpty { tokens.append(current); current = "" }
        }
        func flushSegment() {
            flushWord()
            if !tokens.isEmpty { segments.append(tokens); tokens = [] }
        }

        while idx < command.endIndex {
            let c = command[idx]
            let nextIdx = command.index(after: idx)
            let next: Character? = nextIdx < command.endIndex ? command[nextIdx] : nil
            if let q = quote {
                if c == q {
                    quote = nil
                    idx = nextIdx
                } else if c == "\\" && q == "\"" && nextIdx < command.endIndex {
                    current.append(command[nextIdx])
                    idx = command.index(after: nextIdx)
                } else {
                    current.append(c)
                    idx = nextIdx
                }
                continue
            }
            if c == "'" || c == "\"" {
                quote = c
                idx = nextIdx
            } else if c == "\\" && nextIdx < command.endIndex {
                current.append(command[nextIdx])
                idx = command.index(after: nextIdx)
            } else if c == "#" && current.isEmpty {
                while idx < command.endIndex && command[idx] != "\n" { idx = command.index(after: idx) }
            } else if c == "\n" || c == ";" {
                flushSegment()
                idx = nextIdx
            } else if c == "&" {
                flushSegment()
                idx = next == "&" ? command.index(after: nextIdx) : nextIdx
            } else if c == "|" {
                flushSegment()
                idx = next == "|" ? command.index(after: nextIdx) : nextIdx
            } else if c == ">" || c == "<" {
                flushWord()
                var op = String(c)
                var cursor = nextIdx
                if cursor < command.endIndex {
                    let following = command[cursor]
                    if following == c || (c == ">" && following == "&") {
                        op.append(following)
                        cursor = command.index(after: cursor)
                    }
                }
                tokens.append(op)
                idx = cursor
            } else if c == " " || c == "\t" {
                flushWord()
                idx = nextIdx
            } else {
                current.append(c)
                idx = nextIdx
            }
        }
        flushSegment()
        return segments
    }

    private static func commandSubstitutions(_ command: String) -> [String] {
        var results: [String] = []
        let chars = Array(command)
        var i = 0
        while i < chars.count - 1 {
            if chars[i] == "$" && chars[i + 1] == "(" {
                var depth = 1
                var j = i + 2
                var inner = ""
                while j < chars.count && depth > 0 {
                    if chars[j] == "(" { depth += 1 }
                    else if chars[j] == ")" { depth -= 1 }
                    if depth > 0 { inner.append(chars[j]) }
                    j += 1
                }
                if !inner.isEmpty { results.append(inner) }
                i = j
            } else if chars[i] == "`" {
                var j = i + 1
                var inner = ""
                while j < chars.count && chars[j] != "`" {
                    inner.append(chars[j])
                    j += 1
                }
                if !inner.isEmpty { results.append(inner) }
                i = j + 1
            } else {
                i += 1
            }
        }
        return results
    }

    private static func isEnvAssignment(_ token: String) -> Bool {
        guard let eq = token.firstIndex(of: "="), eq > token.startIndex else { return false }
        let name = token[..<eq]
        return !name.isEmpty && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && !name.first!.isNumber
    }

    private static func gitSubcommand(_ args: [String]) -> (String, [String])? {
        var i = 0
        while i < args.count {
            let t = args[i]
            if ["-C", "-c", "--git-dir", "--work-tree", "--namespace"].contains(t) {
                i += 2
                continue
            }
            if t.hasPrefix("-") {
                i += 1
                continue
            }
            return (t, Array(args.dropFirst(i + 1)))
        }
        return nil
    }

    private static func normalizePath(_ path: String) -> String {
        var p = URL(fileURLWithPath: path).standardizedFileURL.path
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        return p
    }

    private static func resolve(_ raw: String, cwd: String, home: String, stripGlob: Bool = false) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return cwd }
        s = s.replacingOccurrences(of: "${PWD}", with: cwd)
            .replacingOccurrences(of: "$PWD", with: cwd)
            .replacingOccurrences(of: "${HOME}", with: home)
            .replacingOccurrences(of: "$HOME", with: home)
        if s == "~" {
            s = home
        } else if s.hasPrefix("~/") {
            s = home + String(s.dropFirst(1))
        }
        if stripGlob, let range = s.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[")) {
            let prefix = String(s[..<range.lowerBound])
            if prefix.isEmpty {
                s = cwd
            } else if prefix.hasSuffix("/") {
                s = String(prefix.dropLast())
                if s.isEmpty { s = "/" }
            } else {
                let parent = (prefix as NSString).deletingLastPathComponent
                s = parent.isEmpty ? cwd : parent
            }
        }
        if s.hasPrefix("/") { return normalizePath(s) }
        return normalizePath((cwd as NSString).appendingPathComponent(s))
    }

    private static func isTempPath(_ path: String) -> Bool {
        let p = normalizePath(path)
        let tempRoots = ["/tmp", "/private/tmp", "/var/tmp", "/private/var/tmp"]
        if tempRoots.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { return true }
        return p.hasPrefix("/var/folders/") || p.hasPrefix("/private/var/folders/")
    }

    private static func isProtectedSystemPath(_ path: String) -> Bool {
        let p = normalizePath(path)
        if p == "/" { return true }
        if isTempPath(p) { return false }
        return protectedRoots.contains { p == $0 || p.hasPrefix($0 + "/") }
    }

    /// Output sinks such as `2>/dev/null` are normal in build and test commands.
    private static func isSafeWriteSink(_ path: String) -> Bool {
        let p = normalizePath(path)
        return p == "/dev/null" || p == "/dev/stdout" || p == "/dev/stderr" || p == "/dev/tty" || p.hasPrefix("/dev/fd/")
    }

    private static func isRootOrHome(_ path: String, home: String) -> Bool {
        let p = normalizePath(path)
        return p == "/" || p == home
    }

    private static func isSameOrAncestor(_ path: String, of root: String) -> Bool {
        let p = normalizePath(path)
        if p == root { return true }
        if p == "/" { return true }
        return root.hasPrefix(p + "/")
    }

    private static func isSafeTransientPath(_ path: String, projectRoot: String?, home: String) -> Bool {
        let p = normalizePath(path)
        if p == "/" || p == home { return false }
        if let root = projectRoot {
            if p == root { return false }
            if p.hasPrefix(root + "/") {
                let rel = String(p.dropFirst(root.count + 1))
                let first = rel.split(separator: "/").first.map(String.init) ?? ""
                return transientNames.contains(first)
            }
        }
        if isTempPath(p) { return true }
        let components = p.split(separator: "/").map(String.init)
        return components.contains(where: { transientNames.contains($0) })
    }
}

enum CoderAndScreenTools {

    // MARK: - Screen Viewing (`capture_screen`)

    static func captureScreen(mode: String) async -> ToolExecutionResult {
        let frontApp = await MainActor.run {
            NSWorkspace.shared.frontmostApplication?.localizedName ?? "Desktop"
        }

        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("nb-screen-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tmpURL) }

        let captured = await Task.detached(priority: .userInitiated) { () -> (ok: Bool, stderr: String) in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            // -x = silent (no sound), -t png = lossless capture before resize
            proc.arguments = ["-x", "-t", "png", tmpURL.path]
            let errPipe = Pipe()
            proc.standardError = errPipe
            proc.standardOutput = FileHandle.nullDevice
            do {
                try proc.run()
                proc.waitUntilExit()
                let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                return (proc.terminationStatus == 0 && FileManager.default.fileExists(atPath: tmpURL.path), errText)
            } catch {
                return (false, error.localizedDescription)
            }
        }.value

        guard captured.ok, let rawImage = NSImage(contentsOf: tmpURL) else {
            let hint = "Could not capture the screen. Make sure NotchBuddy has Screen Recording permission in System Settings → Privacy & Security → Screen Recording."
            let detail = captured.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return ToolExecutionResult(
                output: detail.isEmpty ? hint : "\(hint) (\(detail))",
                event: ToolEvent(toolName: "capture_screen", summary: "Screen access needed", succeeded: false)
            )
        }

        // Resize to max 1440px wide JPEG for fast, crisp Vision LLM inspection + run Apple Vision OCR
        let processed = await Task.detached(priority: .userInitiated) { () -> (jpeg: Data?, width: Int, height: Int, ocr: String) in
            var proposed = NSRect(origin: .zero, size: rawImage.size)
            guard let cg = rawImage.cgImage(forProposedRect: &proposed, context: nil, hints: nil) else {
                return (nil, 0, 0, "")
            }

            let origW = cg.width
            let origH = cg.height
            let maxW = 1440
            let targetW = min(origW, maxW)
            let targetH = max(1, Int(Double(origH) * (Double(targetW) / Double(max(1, origW)))))

            var jpegData: Data? = nil
            if let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
               let ctx = CGContext(
                   data: nil,
                   width: targetW,
                   height: targetH,
                   bitsPerComponent: 8,
                   bytesPerRow: 0,
                   space: colorSpace,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
               ) {
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
                if let scaled = ctx.makeImage() {
                    let rep = NSBitmapImageRep(cgImage: scaled)
                    jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.78])
                }
            }

            // Apple Vision OCR so BOTH vision and text-only models get exact on-screen text/code/errors
            var lines: [String] = []
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            if (try? handler.perform([request])) != nil,
               let observations = request.results {
                for obs in observations {
                    if let top = obs.topCandidates(1).first?.string {
                        let clean = top.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !clean.isEmpty { lines.append(clean) }
                    }
                }
            }
            let ocrText = String(lines.joined(separator: "\n").prefix(4500))
            return (jpegData, origW, origH, ocrText)
        }.value

        var summaryLines: [String] = [
            "Captured user's macOS screen (\(processed.width)x\(processed.height), frontmost app: \(frontApp))."
        ]
        if processed.ocr.isEmpty {
            summaryLines.append("OCR detected little or no readable text (the screen may be mostly graphics/video, or Screen Recording permission may only show the desktop wallpaper).")
        } else {
            summaryLines.append("Extracted visible on-screen text (Apple Vision OCR):\n\(processed.ocr)")
        }

        return ToolExecutionResult(
            output: summaryLines.joined(separator: "\n\n"),
            event: ToolEvent(toolName: "capture_screen", summary: "Viewed screen (\(frontApp))", succeeded: true),
            attachedImageJPEG: processed.jpeg
        )
    }

    // MARK: - Coding Agent Tools (OpenCode / Claude Code-Class Harness)

    private static func resolvePath(_ raw: String, baseDirectory: String? = nil) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let home = FileManager.default.homeDirectoryForCurrentUser
        let base: URL = {
            if let baseDirectory {
                let trimmedBase = baseDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedBase.isEmpty {
                    return URL(fileURLWithPath: (trimmedBase as NSString).expandingTildeInPath).standardizedFileURL
                }
            }
            return home
        }()
        if trimmed.isEmpty { return base.path }
        let expanded = (trimmed as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") { return (expanded as NSString).standardizingPath }
        // Match run_shell's default cwd so relative paths behave consistently across tools.
        return base.appendingPathComponent(expanded).standardizedFileURL.path
    }

    static func listDir(path rawPath: String, maxDepth: Int, baseDirectory: String? = nil) -> ToolExecutionResult {
        let base = resolvePath(rawPath, baseDirectory: baseDirectory)
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: base, isDirectory: &isDir), isDir.boolValue else {
            return ToolExecutionResult(
                output: "Error: directory not found at '\(base)'.",
                event: ToolEvent(toolName: "list_dir", summary: "Missing dir", succeeded: false)
            )
        }
        let depthLimit = min(max(1, maxDepth), 4)
        let skip: Set<String> = [".git", "node_modules", ".build", "DerivedData", "Pods", ".venv", "venv", ".Trash", "__pycache__"]
        var lines: [String] = []

        func walk(_ dirURL: URL, depth: Int, prefix: String) {
            guard lines.count < 160,
                  let entries = try? fm.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: []) else { return }
            let sorted = entries.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            for entry in sorted {
                guard lines.count < 160 else { return }
                let name = entry.lastPathComponent
                if skip.contains(name) { continue }
                let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                let dir = vals?.isDirectory ?? false
                if dir {
                    lines.append("\(prefix)\(name)/")
                    if depth < depthLimit {
                        walk(entry, depth: depth + 1, prefix: prefix + "  ")
                    }
                } else {
                    let sz = vals?.fileSize ?? 0
                    lines.append("\(prefix)\(name) (\(ByteCountFormatter.string(fromByteCount: Int64(sz), countStyle: .file)))")
                }
            }
        }
        walk(URL(fileURLWithPath: base), depth: 1, prefix: "")
        let label = URL(fileURLWithPath: base).lastPathComponent
        let body = lines.isEmpty ? "(empty directory)" : lines.joined(separator: "\n")
        return ToolExecutionResult(
            output: "Directory \(base) (\(lines.count) entries):\n\(body)",
            event: ToolEvent(toolName: "list_dir", summary: "Listed \(label)/", succeeded: true)
        )
    }

    static func globSearch(pattern: String, path rawPath: String, baseDirectory: String? = nil) -> ToolExecutionResult {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = resolvePath(rawPath, baseDirectory: baseDirectory)
        guard !trimmed.isEmpty, let regex = globRegex(trimmed) else {
            return ToolExecutionResult(output: "Error: empty or invalid glob pattern.", event: ToolEvent(toolName: "glob_search", summary: "Invalid glob", succeeded: false))
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: base, isDirectory: &isDirectory), isDirectory.boolValue,
              let iterator = FileManager.default.enumerator(at: URL(fileURLWithPath: base), includingPropertiesForKeys: [.isRegularFileKey], options: []) else {
            return ToolExecutionResult(output: "Error: directory not found at '\(base)'.", event: ToolEvent(toolName: "glob_search", summary: "Missing dir", succeeded: false))
        }
        let skipped: Set<String> = [".git", "node_modules", ".build", "DerivedData", "Pods", ".venv", "venv", ".Trash", "__pycache__"]
        let basePrefix = base.hasSuffix("/") ? base : base + "/"
        var matches: [String] = []
        for case let url as URL in iterator {
            if matches.count >= 200 { break }
            let name = url.lastPathComponent
            if skipped.contains(name) {
                iterator.skipDescendants()
                continue
            }
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]), values.isRegularFile == true else { continue }
            let relative = String(url.path.dropFirst(basePrefix.count))
            // A pattern without a slash matches filenames at any depth; paths use the full relative path.
            let candidate = trimmed.contains("/") ? relative : name
            let range = NSRange(candidate.startIndex..., in: candidate)
            if regex.firstMatch(in: candidate, range: range) != nil {
                matches.append(relative)
            }
        }
        let body = matches.isEmpty ? "No files matched." : matches.joined(separator: "\n")
        return ToolExecutionResult(
            output: "Glob '\(trimmed)' in \(base): \(matches.count) match(es)\(matches.count == 200 ? " (capped)" : "")\n\(body)",
            event: ToolEvent(toolName: "glob_search", summary: "Glob \(trimmed) (\(matches.count))", succeeded: true)
        )
    }

    private static func globRegex(_ glob: String) -> NSRegularExpression? {
        let chars = Array(glob)
        var pattern = "^"
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if char == "*", index + 1 < chars.count, chars[index + 1] == "*" {
                index += 2
                if index < chars.count, chars[index] == "/" {
                    pattern += "(?:.*/)?"
                    index += 1
                } else {
                    pattern += ".*"
                }
                continue
            }
            switch char {
            case "*": pattern += "[^/]*"
            case "?": pattern += "[^/]"
            case ".", "+", "(", ")", "[", "]", "{", "}", "^", "$", "|", "\\": pattern += "\\\(char)"
            default: pattern += String(char)
            }
            index += 1
        }
        pattern += "$"
        return try? NSRegularExpression(pattern: pattern)
    }

    static func readFile(path rawPath: String, startLine: Int?, endLine: Int?, baseDirectory: String? = nil) -> ToolExecutionResult {
        let path = resolvePath(rawPath, baseDirectory: baseDirectory)
        guard FileManager.default.isReadableFile(atPath: path) else {
            return ToolExecutionResult(
                output: "Error: file not found or unreadable at '\(path)'.",
                event: ToolEvent(toolName: "read_file", summary: "Read failed", succeeded: false)
            )
        }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return ToolExecutionResult(
                output: "Error: could not read bytes from '\(path)'.",
                event: ToolEvent(toolName: "read_file", summary: "Read failed", succeeded: false)
            )
        }
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return ToolExecutionResult(
                output: "Error: '\(path)' appears to be a binary file (\(data.count) bytes).",
                event: ToolEvent(toolName: "read_file", summary: "Binary file", succeeded: false)
            )
        }
        let allLines = text.components(separatedBy: "\n")
        let total = allLines.count
        let start = max(1, startLine ?? 1)
        let defaultEnd = min(total, start + 249)
        let end = min(total, start + 249, max(start, endLine ?? defaultEnd))
        let slice = allLines[(start - 1)..<end].enumerated().map { idx, line in
            "\(start + idx): \(line)"
        }.joined(separator: "\n")
        let capped = String(slice.prefix(14000))
        let name = URL(fileURLWithPath: path).lastPathComponent
        return ToolExecutionResult(
            output: "File \(path) (lines \(start)-\(end) of \(total)):\n\(capped)",
            event: ToolEvent(toolName: "read_file", summary: "Read \(name) (\(start)-\(end))", succeeded: true)
        )
    }

    static func editFile(path rawPath: String, oldText: String, newText: String, baseDirectory: String? = nil) -> ToolExecutionResult {
        let path = resolvePath(rawPath, baseDirectory: baseDirectory)
        let name = URL(fileURLWithPath: path).lastPathComponent
        guard !oldText.isEmpty else {
            return ToolExecutionResult(
                output: "Error: 'old_text' cannot be empty. Use write_file to create a new file.",
                event: ToolEvent(toolName: "edit_file", summary: "Empty target", succeeded: false)
            )
        }
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            return ToolExecutionResult(
                output: "Error: could not read UTF-8 file at '\(path)'.",
                event: ToolEvent(toolName: "edit_file", summary: "Edit failed", succeeded: false)
            )
        }
        // Count occurrences so we catch ambiguous edits cleanly
        var ranges: [Range<String.Index>] = []
        var searchStart = content.startIndex
        while let r = content.range(of: oldText, range: searchStart..<content.endIndex) {
            ranges.append(r)
            searchStart = r.upperBound
        }
        if ranges.isEmpty {
            return ToolExecutionResult(
                output: "Error: 'old_text' was not found verbatim in '\(path)'. Re-read the file with read_file to match exact indentation and whitespace.",
                event: ToolEvent(toolName: "edit_file", summary: "Target not found", succeeded: false)
            )
        }
        if ranges.count > 1 {
            return ToolExecutionResult(
                output: "Error: 'old_text' matched \(ranges.count) locations in '\(path)'. Include 2-3 surrounding lines in old_text so the match is unique.",
                event: ToolEvent(toolName: "edit_file", summary: "Ambiguous edit", succeeded: false)
            )
        }
        var updated = content
        updated.replaceSubrange(ranges[0], with: newText)
        do {
            try updated.write(toFile: path, atomically: true, encoding: .utf8)
            let oldCount = oldText.components(separatedBy: "\n").count
            let newCount = newText.components(separatedBy: "\n").count
            return ToolExecutionResult(
                output: "Edited '\(path)' successfully (replaced \(oldCount) line(s) with \(newCount) line(s)).",
                event: ToolEvent(toolName: "edit_file", summary: "Edited \(name) (+\(newCount)/-\(oldCount))", succeeded: true)
            )
        } catch {
            return ToolExecutionResult(
                output: "Error writing '\(path)': \(error.localizedDescription)",
                event: ToolEvent(toolName: "edit_file", summary: "Write error", succeeded: false)
            )
        }
    }

    static func writeFile(path rawPath: String, content: String, baseDirectory: String? = nil) -> ToolExecutionResult {
        let path = resolvePath(rawPath, baseDirectory: baseDirectory)
        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: url, atomically: true, encoding: .utf8)
            let lineCount = content.components(separatedBy: "\n").count
            return ToolExecutionResult(
                output: "Wrote '\(path)' (\(lineCount) lines, \(content.utf8.count) bytes).",
                event: ToolEvent(toolName: "write_file", summary: "Wrote \(url.lastPathComponent)", succeeded: true)
            )
        } catch {
            return ToolExecutionResult(
                output: "Error writing '\(path)': \(error.localizedDescription)",
                event: ToolEvent(toolName: "write_file", summary: "Write failed", succeeded: false)
            )
        }
    }

    static func grepSearch(pattern: String, path rawPath: String, glob: String?, baseDirectory: String? = nil) async -> ToolExecutionResult {
        let base = resolvePath(rawPath, baseDirectory: baseDirectory)
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ToolExecutionResult(
                output: "Error: empty grep pattern.",
                event: ToolEvent(toolName: "grep_search", summary: "Empty pattern", succeeded: false)
            )
        }
        let result = await Task.detached(priority: .userInitiated) { () -> String in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/grep")
            var args = [
                "-rnE",
                "--exclude-dir=.git",
                "--exclude-dir=node_modules",
                "--exclude-dir=.build",
                "--exclude-dir=DerivedData",
                "--exclude-dir=.venv",
                "--exclude-dir=Pods",
                "--binary-files=without-match"
            ]
            if let glob, !glob.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                args.append("--include=\(glob.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            args.append(trimmed)
            args.append(base)
            proc.arguments = args
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                return String(data: data, encoding: .utf8) ?? ""
            } catch {
                return "Search error: \(error.localizedDescription)"
            }
        }.value

        let lines = result.split(separator: "\n", omittingEmptySubsequences: true)
        if lines.isEmpty {
            return ToolExecutionResult(
                output: "No matches for '\(trimmed)' in \(base).",
                event: ToolEvent(toolName: "grep_search", summary: "0 matches for \"\(trimmed)\"", succeeded: true)
            )
        }
        let clipped = lines.prefix(60).joined(separator: "\n")
        let truncatedNote = lines.count > 60 ? "\n… (\(lines.count - 60) more matches omitted)" : ""
        return ToolExecutionResult(
            output: "Found \(lines.count) match(es) for '\(trimmed)':\n\(String(clipped.prefix(9000)))\(truncatedNote)",
            event: ToolEvent(toolName: "grep_search", summary: "Grep \"\(trimmed)\" (\(lines.count))", succeeded: true)
        )
    }

    static func runShell(
        command: String,
        cwd: String?,
        timeoutSeconds: Int? = nil,
        baseDirectory: String? = nil,
        confirm: (@Sendable (ShellSafetyPrompt) async -> Bool)? = nil
    ) async -> ToolExecutionResult {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ToolExecutionResult(
                output: "Error: empty shell command.",
                event: ToolEvent(toolName: "run_shell", summary: "Empty command", succeeded: false)
            )
        }
        let timeoutBudget = max(1, min(600, timeoutSeconds ?? 120))
        let dirPath: String
        if let cwd, !cwd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            dirPath = resolvePath(cwd, baseDirectory: baseDirectory)
        } else {
            dirPath = resolvePath("", baseDirectory: baseDirectory)
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dirPath, isDirectory: &isDirectory), isDirectory.boolValue else {
            return ToolExecutionResult(
                output: "Error: working directory not found at '\(dirPath)'.",
                event: ToolEvent(toolName: "run_shell", summary: "Missing working directory", succeeded: false)
            )
        }

        let shortCmd = String(trimmed.prefix(26))
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if let reason = ShellSafetyPolicy.catastrophicReason(command: trimmed, cwd: dirPath, home: home) {
            return ToolExecutionResult(
                output: "Refused: dangerous system command blocked for safety (\(reason)).",
                event: ToolEvent(toolName: "run_shell", summary: "Blocked unsafe cmd", succeeded: false)
            )
        }
        let projectRoot = baseDirectory.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        if let reason = ShellSafetyPolicy.destructiveReason(command: trimmed, cwd: dirPath, projectRoot: projectRoot, home: home) {
            let prompt = ShellSafetyPrompt(command: trimmed, reason: reason, directory: dirPath)
            guard let confirm else {
                return ToolExecutionResult(
                    output: "Confirmation required before running this destructive command: \(reason). No confirmation is available, so the command was not run.",
                    event: ToolEvent(toolName: "run_shell", summary: "Needs confirmation: \(shortCmd)", succeeded: false)
                )
            }
            let approved = await confirm(prompt)
            guard approved else {
                return ToolExecutionResult(
                    output: "Canceled by user: destructive command was not run (\(reason)). Do not retry it unless the user explicitly asks again. Continue with a safe alternative or ask the user how to proceed.",
                    event: ToolEvent(toolName: "run_shell", summary: "Canceled: \(shortCmd)", succeeded: false)
                )
            }
        }
        let exec = await Task.detached(priority: .userInitiated) { () -> (status: Int32, output: String, timedOut: Bool) in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
            proc.arguments = ["-lc", trimmed]
            if FileManager.default.fileExists(atPath: dirPath) {
                proc.currentDirectoryURL = URL(fileURLWithPath: dirPath)
            }
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            let termination = ShellTermination()
            let exitTask = Task { () -> Int32 in
                await withCheckedContinuation { cont in
                    termination.attach(cont)
                    proc.terminationHandler = { process in
                        termination.finish(process.terminationStatus)
                    }
                    do {
                        try proc.run()
                    } catch {
                        termination.finish(-1)
                    }
                }
            }
            let timeoutTask = Task {
                do {
                    try await Task.sleep(for: .seconds(timeoutBudget))
                } catch {
                    return
                }
                guard termination.markTimedOut() else { return }
                proc.terminate()
                try? await Task.sleep(for: .milliseconds(250))
                if !termination.isFinished {
                    kill(proc.processIdentifier, SIGKILL)
                }
            }
            let status = await exitTask.value
            timeoutTask.cancel()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            return (status, text, termination.timedOut)
        }.value

        let clipped = String(exec.output.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16000))
        if exec.timedOut {
            return ToolExecutionResult(
                output: "Command timed out after \(timeoutBudget)s.\nPartial output:\n\(clipped)",
                event: ToolEvent(toolName: "run_shell", summary: "Timed out: \(shortCmd)", succeeded: false)
            )
        }
        let body = clipped.isEmpty ? "(no output)" : clipped
        return ToolExecutionResult(
            output: "Exit code: \(exec.status)\n\(body)",
            event: ToolEvent(toolName: "run_shell", summary: "Ran `\(shortCmd)` (\(exec.status))", succeeded: exec.status == 0)
        )
    }
}
