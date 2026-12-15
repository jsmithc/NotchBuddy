import AppKit
import Foundation

private actor TestSink {
    var finalText = ""
    var events: [ToolEvent] = []
    func addEvent(_ ev: ToolEvent) { events.append(ev) }
    func resetText() { finalText = "" }
    func setText(_ t: String) { finalText = t }
}

// CLI test harness for live verification & prompt tuning of tool calling + web search:
// NotchBuddy --test-agent <endpoint> <model> "<prompt>"
if let idx = CommandLine.arguments.firstIndex(of: "--test-agent"),
   idx + 3 < CommandLine.arguments.count {
    let endpoint = CommandLine.arguments[idx + 1]
    let model = CommandLine.arguments[idx + 2]
    let prompt = CommandLine.arguments[idx + 3]

    let tier = ModelSizeTier.classify(modelName: model, provider: .lapis)
    setbuf(stdout, nil)
    print("Model: \(model) | Tier: \(tier.badgeLabel)")
    print("Prompt: \(prompt)")

    var done = false
    let sink = TestSink()
    Task.detached {
        do {
            try await AIChatController.runAgentLoop(
                provider: .lapis,
                endpoint: endpoint,
                model: model,
                apiKey: "",
                persona: .assistant,
                history: [ChatMessage(role: .user, text: prompt, attachmentName: nil, timestamp: Date())],
                latestAttachment: nil,
                onToolStatus: { st in
                    if let st { print("  [status] \(st)") }
                },
                onToolEvent: { ev in
                    await sink.addEvent(ev)
                    print("  [tool] \(ev.toolName): \(ev.summary) (ok=\(ev.succeeded))")
                },
                onResetAnswerText: { await sink.resetText() },
                onTextUpdate: { await sink.setText($0) }
            )
            let count = await sink.events.count
            let answer = await sink.finalText
            print("Tool calls made: \(count)")
            print("Final Answer:\n\(answer)")
        } catch {
            print("ERROR: \(error.localizedDescription)")
        }
        await MainActor.run { done = true }
    }
    while !done {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
