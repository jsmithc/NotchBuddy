import AppKit
import ApplicationServices
import Foundation

/// Reads native player controls through the user's existing Accessibility grant.
/// Page content, URLs and browser history are never traversed.
enum AccessibilityMediaReader {
    struct Element: Codable, Sendable {
        let role: String
        let title: String
        let detail: String
        let value: String
        let identifier: String
        var containerTitle: String = ""
    }
    static func elements(bundle: String) -> [Element] {
        guard AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else { return [] }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.12)
        var queue: [(AXUIElement, Int, String)] = [(root, 0, "")]
        var output: [Element] = []
        var index = 0
        let deadline = Date().addingTimeInterval(0.45)
        while index < queue.count, index < 240, Date() < deadline {
            let (node, depth, container) = queue[index]; index += 1
            let role = string(node, kAXRoleAttribute)
            if role == "AXWebArea" || role == kAXMenuBarRole || role == kAXMenuRole { continue }
            let attributes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXIdentifierAttribute]
            var values: CFArray?
            _ = AXUIElementCopyMultipleAttributeValues(node, attributes as CFArray, [], &values)
            let fields = values as? [Any] ?? []
            func field(_ index: Int) -> String { index < fields.count ? String((fields[index] as? String ?? "").prefix(240)) : "" }
            let element = Element(role: role, title: field(0), detail: field(1), value: field(2), identifier: field(3), containerTitle: container)
            if !element.title.isEmpty || !element.detail.isEmpty || !element.value.isEmpty || !element.identifier.isEmpty { output.append(element) }
            guard depth < 10 else { continue }
            var children: CFTypeRef?
            if AXUIElementCopyAttributeValue(node, kAXChildrenAttribute as CFString, &children) == .success, let children = children as? [AXUIElement] {
                let label = role == kAXRadioButtonRole ? element.title : container
                queue += children.prefix(80).map { ($0, depth + 1, label) }
            }
        }
        return output
    }
    private static func string(_ node: AXUIElement, _ attribute: String) -> String {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, attribute as CFString, &result) == .success else { return "" }
        return (result as? String).map { String($0.prefix(240)) } ?? ""
    }

    static func track(bundle: String, elements: [Element]) -> AudioTrackInfo? {
        let controls = elements.filter { $0.role == kAXButtonRole || $0.role == "AXMenuButton" }
        if bundle == "com.apple.Music" || bundle == "com.spotify.client" {
            let explicit = elements.first { $0.identifier.contains("isPlaying=") }?.identifier
            let explicitPlaying = explicit.map { $0.contains("isPlaying=true") }
            let pause = controls.contains { normalized($0) == "pause" || $0.identifier.lowercased().contains("pause") }
            let play = controls.contains { normalized($0) == "play" }
            guard explicitPlaying != nil || pause || play else { return nil }
            let labels = elements.filter { $0.role == kAXStaticTextRole }.map { $0.value.isEmpty ? $0.title : $0.value }.filter { !$0.isEmpty }
            let title = elements.first(where: { $0.identifier.lowercased().contains("tracktitle") }).map { $0.value.isEmpty ? $0.title : $0.value }
            return AudioTrackInfo(app: bundle == "com.apple.Music" ? .music : .spotify, title: title ?? "\(bundle == "com.apple.Music" ? "Apple Music" : "Spotify") playback", artist: "", isPlaying: explicitPlaying ?? pause, hasTrack: explicitPlaying == true || pause || !labels.isEmpty)
        }
        if bundle == "com.apple.Safari" {
            let playing = elements.filter { element in
                let label = (element.title + " " + element.detail).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                guard !label.contains("unmute") else { return false }
                return label.contains("mute this tab") || label.contains("mute tab") || label.contains("mute audio") || label.contains("playing audio") || label.contains("audio playing") || label.contains("mute all tabs")
            }.sorted { !$0.containerTitle.isEmpty && $1.containerTitle.isEmpty }.first
            guard let playing else { return nil }
            let title = playing.containerTitle.isEmpty ? "Safari audio" : playing.containerTitle
            return AudioTrackInfo(app: .browser, title: title.replacingOccurrences(of: " - YouTube", with: ""), artist: title.contains("YouTube") ? "YouTube · Safari" : "Safari", isPlaying: !normalized(playing).contains("unmute"), hasTrack: true)
        }
        return nil
    }
    private static func normalized(_ element: Element) -> String {
        (element.detail.isEmpty ? element.title : element.detail).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
