import AppKit
import ApplicationServices
import Carbon
import Foundation
import Observation

enum SelectionQuickAction: String, CaseIterable, Identifiable {
    case explain = "Explain"
    case rewrite = "Rewrite"
    case fix = "Fix"
    case summarize = "Summarize"
    case codeReview = "Review"
    case askBuddy = "Ask…"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .explain: return "lightbulb.fill"
        case .rewrite: return "wand.and.stars"
        case .fix: return "checkmark.seal.fill"
        case .summarize: return "text.alignleft"
        case .codeReview: return "chevron.left.forwardslash.chevron.right"
        case .askBuddy: return "bubble.left.fill"
        }
    }

    var isDirectReplacement: Bool {
        self == .rewrite || self == .fix
    }

    func buildPrompt(for selection: String) -> String {
        switch self {
        case .explain:
            return "Explain the following selection clearly and concisely:\n\n\"\"\"\n\(selection)\n\"\"\""
        case .rewrite:
            return "Rewrite the following text so it is clearer, sharper, and more natural. Output ONLY the rewritten text with no preamble or quotes:\n\n\(selection)"
        case .fix:
            return "Fix grammar, spelling, punctuation, and clarity while preserving the original meaning and tone. Output ONLY the corrected text with no preamble or quotes:\n\n\(selection)"
        case .summarize:
            return "Summarize the following selection in 2–4 crisp bullet points:\n\n\"\"\"\n\(selection)\n\"\"\""
        case .codeReview:
            return "Review this code snippet concisely — flag any bugs, edge cases, or cleaner improvements:\n\n```\n\(selection)\n```"
        case .askBuddy:
            return ""
        }
    }
}

/// Captures highlighted text in any macOS app via `⌥⇧B` (AXSelectedText with clipboard-preserving fallback)
/// and runs instant 1-click Buddy transforms with Copy and Replace Selection support.
@MainActor
@Observable
final class SelectionActionController {
    var isPresented: Bool = false
    var selectedText: String = ""
    var sourceAppName: String = ""
    var activeAction: SelectionQuickAction?
    var sessionID: UUID?
    var statusNote: String?

    var onPresentationChanged: (() -> Void)?

    @ObservationIgnored private var sourceApp: NSRunningApplication?

    func triggerFromHotkey() {
        let front = NSWorkspace.shared.frontmostApplication
        sourceApp = front
        sourceAppName = front?.localizedName ?? "App"
        activeAction = nil
        sessionID = nil
        statusNote = nil

        // 1. Primary: zero-disruption Accessibility AXSelectedText
        if let axText = Self.readAXSelectedText(), !axText.isEmpty {
            selectedText = String(axText.prefix(8000))
            isPresented = true
            onPresentationChanged?()
            return
        }

        // 2. Fallback: clipboard-preserving synthetic Cmd+C (for browsers / Electron apps)
        Task { @MainActor [weak self] in
            guard let self else { return }
            let captured = await Self.captureViaClipboardFallback()
            if let captured, !captured.isEmpty {
                self.selectedText = String(captured.prefix(8000))
                self.statusNote = nil
            } else if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !clip.isEmpty {
                self.selectedText = String(clip.prefix(8000))
                self.statusNote = "Using latest clipboard text (no active selection detected)"
            } else {
                self.selectedText = ""
                self.statusNote = "Select text in any app, then press ⌥⇧B"
            }
            self.isPresented = true
            self.onPresentationChanged?()
        }
    }

    func dismiss() {
        isPresented = false
        activeAction = nil
        statusNote = nil
        onPresentationChanged?()
    }

    func run(_ action: SelectionQuickAction, state: BuddyState) {
        let trimmed = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusNote = "No selected text to process"
            return
        }

        if action == .askBuddy {
            let newID = state.aiChat.newChat()
            state.aiChat.attach(ChatAttachment(name: "Selection (\(sourceAppName))", imagePNG: nil, textContent: trimmed), to: newID)
            dismiss()
            state.expand(tab: .buddy)
            state.onRequestKeyFocus?()
            return
        }

        activeAction = action
        statusNote = nil
        let targetPersona: AgentPersona = (action == .codeReview) ? .coder : .concise
        let newID = state.aiChat.newChat(persona: targetPersona)
        sessionID = newID
        state.aiChat.send(prompt: action.buildPrompt(for: trimmed), using: state.prefs, in: newID)
    }

    func copyResult(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(clean, forType: .string)
        statusNote = "Copied!"
    }

    func replaceSelection(with text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let app = sourceApp
        dismiss()

        let pb = NSPasteboard.general
        let previous = pb.string(forType: .string)
        pb.clearContents()
        pb.setString(clean, forType: .string)

        app?.activate(options: [.activateAllWindows])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            Self.sendCommandKey(virtualKey: CGKeyCode(kVK_ANSI_V))
            // Restore prior clipboard text after paste settles
            if let previous {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    if pb.string(forType: .string) == clean {
                        pb.clearContents()
                        pb.setString(previous, forType: .string)
                    }
                }
            }
        }
    }

    // MARK: - Accessibility & Synthetic Copy/Paste Helpers

    private static func readAXSelectedText() -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focused = focusedRef else {
            return nil
        }
        let axElement = focused as! AXUIElement
        var selectedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axElement, kAXSelectedTextAttribute as CFString, &selectedRef) == .success,
              let text = selectedRef as? String else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func captureViaClipboardFallback() async -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let pb = NSPasteboard.general
        let previousText = pb.string(forType: .string)
        let beforeCount = pb.changeCount

        sendCommandKey(virtualKey: CGKeyCode(kVK_ANSI_C))
        try? await Task.sleep(for: .milliseconds(95))

        guard pb.changeCount != beforeCount else { return nil }
        let captured = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)

        // Restore user's previous clipboard cleanly
        if let previousText {
            pb.clearContents()
            pb.setString(previousText, forType: .string)
        }
        return (captured?.isEmpty == false) ? captured : nil
    }

    private static func sendCommandKey(virtualKey: CGKeyCode) {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: false) else {
            return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
