import AppKit
import SwiftUI

/// Single-line text field for Buddy chat with slash-command key handling:
/// - Tab completes the first matching command.
/// - Left/Right arrows move the highlight over matching commands while completing.
/// - Enter completes the highlighted command, or sends the typed text when nothing is highlighted.
struct CommandInputField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var fontSize: CGFloat
    @Binding var isFocused: Bool
    var onSubmit: () -> Void
    var onCompletionChange: ([SlashCommand], Int?) -> Void
    var onFocusChange: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(frame: .zero)
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.textColor = NSColor.white.withAlphaComponent(0.95)
        field.font = NSFont.systemFont(ofSize: fontSize)
        field.placeholderAttributedString = placeholderString()
        field.stringValue = text
        context.coordinator.field = field
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        nsView.font = NSFont.systemFont(ofSize: fontSize)
        nsView.placeholderAttributedString = placeholderString()
        if nsView.stringValue != text {
            nsView.stringValue = text
            if let editor = nsView.currentEditor() as? NSTextView {
                editor.string = text
                editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            }
            context.coordinator.syncDraft(text)
        }
        // Programmatic focus requests (for example after dropping a file).
        if isFocused {
            if nsView.window != nil, nsView.currentEditor() == nil {
                let coordinator = context.coordinator
                DispatchQueue.main.async { [weak nsView, weak coordinator] in
                    guard let nsView, let coordinator, coordinator.parent.isFocused,
                          let window = nsView.window, nsView.currentEditor() == nil else { return }
                    if !window.isKeyWindow {
                        NSApp.activate(ignoringOtherApps: true)
                        window.makeKey()
                    }
                    let ok = window.makeFirstResponder(nsView)
                    if ok { nsView.selectText(nil) }
                    if ok, nsView.currentEditor() != nil, coordinator.parent.isFocused {
                        coordinator.parent.onFocusChange?(true)
                    }
                }
            }
        } else if nsView.currentEditor() != nil, !context.coordinator.isEditing {
            let coordinator = context.coordinator
            DispatchQueue.main.async { [weak nsView, weak coordinator] in
                guard let nsView, let coordinator, nsView.currentEditor() != nil else { return }
                if coordinator.parent.isFocused { return }
                nsView.window?.makeFirstResponder(nil)
            }
        }
    }

    private func placeholderString() -> NSAttributedString {
        NSAttributedString(
            string: placeholder,
            attributes: [
                .font: NSFont.systemFont(ofSize: fontSize),
                .foregroundColor: NSColor.white.withAlphaComponent(0.42)
            ]
        )
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CommandInputField
        var state = SlashCompletionState()
        var isEditing = false
        weak var field: NSTextField?
        private var isApplyingCompletion = false
        private var isSyncingText = false
        init(_ parent: CommandInputField) {
            self.parent = parent
        }

        func syncDraft(_ draft: String) {
            guard !isSyncingText else { return }
            isSyncingText = true
            state.update(draft: draft)
            parent.onCompletionChange(state.options, state.selectedIndex)
            isSyncingText = false
        }

        private func notifyCompletion() {
            parent.onCompletionChange(state.options, state.selectedIndex)
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            isEditing = true
            parent.isFocused = true
            parent.onFocusChange?(true)
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            isEditing = false
            parent.isFocused = false
            parent.onFocusChange?(false)
            if !state.options.isEmpty {
                state = SlashCompletionState()
                notifyCompletion()
            }
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let value = field.stringValue
            guard !isApplyingCompletion, !isSyncingText else { return }
            if parent.text != value { parent.text = value }
            state.update(draft: value)
            notifyCompletion()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // Keep completion state in sync with the field editor text before acting on a key.
            if state.options != SlashCommands.matches(for: textView.string) {
                state.update(draft: textView.string)
                notifyCompletion()
            }

            switch commandSelector {
            case #selector(NSResponder.insertTab(_:)):
                if let first = state.options.first {
                    apply(first, field: control as? NSTextField, textView: textView)
                    return true
                }
                return false

            case #selector(NSResponder.insertBacktab(_:)):
                return false

            case #selector(NSResponder.moveRight(_:)):
                if !state.options.isEmpty {
                    state.moveRight()
                    notifyCompletion()
                    return true
                }
                return false

            case #selector(NSResponder.moveLeft(_:)):
                if !state.options.isEmpty {
                    state.moveLeft()
                    notifyCompletion()
                    return true
                }
                return false

            case #selector(NSResponder.insertNewline(_:)),
                 #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                if let selected = state.selectedCommand {
                    apply(selected, field: control as? NSTextField, textView: textView)
                    return true
                }
                // Plain Enter sends exactly what is typed.
                let value = textView.string
                if parent.text != value { parent.text = value }
                parent.onSubmit()
                return true

            case #selector(NSResponder.cancelOperation(_:)):
                if !state.options.isEmpty {
                    state = SlashCompletionState()
                    notifyCompletion()
                    return true
                }
                return false

            default:
                return false
            }
        }

        private func apply(_ command: SlashCommand, field: NSTextField?, textView: NSTextView) {
            let completed = SlashCommands.completedText(for: command)
            isApplyingCompletion = true
            parent.text = completed
            textView.string = completed
            field?.stringValue = completed
            state.update(draft: completed)
            notifyCompletion()
            textView.setSelectedRange(NSRange(location: (completed as NSString).length, length: 0))
            isApplyingCompletion = false
        }
    }
}

/// Width of a string in the same font as the command input, used to place inline completions
/// directly after the typed text inside the quick-chat input pill.
func commandInputTextWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: fontSize)]
    return (text as NSString).size(withAttributes: attrs).width
}

/// Inline completion strip shown inside the quick-chat input row (does not cover session text).
struct InlineSlashCompletionView: View {
    let options: [SlashCommand]
    let selectedIndex: Int?
    let fontSize: CGFloat
    let accent: Color

    var body: some View {
        HStack(spacing: 0) {
            Text("{")
                .foregroundStyle(.white.opacity(0.38))
            ForEach(Array(options.enumerated()), id: \.element.id) { index, command in
                Text(command.token)
                    .fontWeight(index == selectedIndex ? .bold : .regular)
                    .foregroundStyle(index == selectedIndex ? Color.white : Color.white.opacity(0.46))
                    .padding(.horizontal, index == selectedIndex ? 3 : 0)
                    .padding(.vertical, index == selectedIndex ? 1 : 0)
                    .background(
                        index == selectedIndex ? accent.opacity(0.55) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 4)
                    )
                if index < options.count - 1 {
                    Text(", ")
                        .foregroundStyle(.white.opacity(0.32))
                }
            }
            Text("}")
                .foregroundStyle(.white.opacity(0.38))
        }
        .font(.system(size: fontSize))
        .lineLimit(1)
        .truncationMode(.tail)
        .allowsHitTesting(false)
    }
}

/// Popup-style completion list for the full Buddy chat page.
struct SlashCommandPopupView: View {
    let options: [SlashCommand]
    let selectedIndex: Int?
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, command in
                let isSelected = index == selectedIndex
                HStack(spacing: 7) {
                    Image(systemName: command.icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : accent)
                        .frame(width: 14)
                    Text(command.token)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.92))
                    if !command.argsHint.isEmpty {
                        Text(command.argsHint)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer(minLength: 10)
                    Text(command.summary)
                        .font(.system(size: 9.5))
                        .foregroundStyle(isSelected ? .white.opacity(0.82) : .white.opacity(0.48))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    isSelected ? accent.opacity(0.40) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6)
                )
            }
            HStack(spacing: 8) {
                Text("← → choose · Tab complete first · Enter send typed")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.38))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.top, 3)
            .padding(.bottom, 1)
        }
        .padding(5)
        .frame(width: 330)
        .background(
            RoundedRectangle(cornerRadius: 11)
                .fill(Color.black.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 12, y: 4)
    }
}
