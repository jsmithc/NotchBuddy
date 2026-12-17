import SwiftUI

/// In-chat confirmation card for destructive Coder shell commands.
struct ChatShellConfirmationView: View {
    let prompt: ShellSafetyPrompt
    let onAllow: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("Confirm destructive command")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            Text(prompt.reason)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
            Text(prompt.command)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(.white.opacity(0.76))
                .lineLimit(3)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if !prompt.directory.isEmpty {
                Text("Folder: \(prompt.directory)")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            HStack(spacing: 6) {
                Button("Cancel", action: onCancel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.1), in: Capsule())
                    .buttonStyle(.plain)
                Button("Allow once", action: onAllow)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.8), in: Capsule())
                    .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.top, 1)
        }
        .padding(8)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.45), lineWidth: 0.8)
        )
    }
}
