import Foundation
import Observation

/// Opt-in proactive notices shown in the notch pill. Every notice is local and easy to switch off.
enum ProactiveTrigger: Equatable {
    case meetingSoon(title: String, minutes: Int, joinURL: URL?)
    case reminderDue(title: String)
    case lowBattery(percent: Int)
}

enum ProactivePlanner {
    struct Notice: Equatable {
        let title: String
        let subtitle: String
        let icon: String
        let tint: String
        let actionURL: URL?
    }

    static func meetingTrigger(title: String, start: Date, joinURL: URL?, now: Date, enabled: Bool, windowMinutes: Int = 10) -> ProactiveTrigger? {
        guard enabled else { return nil }
        let minutes = Int(ceil(start.timeIntervalSince(now) / 60.0))
        guard minutes >= 0, minutes <= windowMinutes else { return nil }
        return .meetingSoon(title: title, minutes: minutes, joinURL: joinURL)
    }

    static func reminderTrigger(title: String, due: Date?, now: Date, enabled: Bool, windowMinutes: Int = 30) -> ProactiveTrigger? {
        guard enabled, let due else { return nil }
        let lateness = now.timeIntervalSince(due)
        guard lateness >= 0, lateness <= Double(windowMinutes * 60) else { return nil }
        return .reminderDue(title: title)
    }

    static func batteryTrigger(percent: Int, isPluggedIn: Bool, enabled: Bool, threshold: Int = 15) -> ProactiveTrigger? {
        guard enabled, !isPluggedIn, percent <= threshold else { return nil }
        return .lowBattery(percent: percent)
    }

    static func notice(for trigger: ProactiveTrigger) -> Notice {
        switch trigger {
        case .meetingSoon(let title, let minutes, let joinURL):
            let when = minutes <= 0 ? "starting now" : "in \(minutes) min"
            return Notice(
                title: "\(title) · \(when)",
                subtitle: joinURL == nil ? "Open Calendar for details" : "Click to join or view in Calendar",
                icon: "calendar.badge.clock",
                tint: "cyan",
                actionURL: joinURL ?? URL(string: "notchbuddy://tab?name=calendar")
            )
        case .reminderDue(let title):
            return Notice(
                title: "Reminder due: \(title)",
                subtitle: "Open Calendar & Reminders",
                icon: "checklist",
                tint: "orange",
                actionURL: URL(string: "notchbuddy://tab?name=calendar")
            )
        case .lowBattery(let percent):
            return Notice(
                title: "Battery low · \(percent)%",
                subtitle: "Plug in your Mac",
                icon: "battery.25percent",
                tint: "red",
                actionURL: nil
            )
        }
    }
}

@MainActor
@Observable
final class ProactiveHelperController {
    var onNotice: ((ProactivePlanner.Notice) -> Void)?
    var lastFired: [String: Date] = [:]
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var tick: (() -> Void)?

    func start(tick: @escaping () -> Void) {
        stop()
        self.tick = tick
        let timer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick?() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        tick = nil
    }

    func canFire(key: String, now: Date = Date(), cooldown: TimeInterval = 6 * 3600) -> Bool {
        if let last = lastFired[key], now.timeIntervalSince(last) < cooldown { return false }
        lastFired[key] = now
        return true
    }

    func reset(key: String) {
        lastFired.removeValue(forKey: key)
    }

    func fire(_ trigger: ProactiveTrigger, key: String, now: Date = Date()) {
        guard canFire(key: key, now: now) else { return }
        let kind: String
        switch trigger {
        case .meetingSoon: kind = "meeting"
        case .reminderDue: kind = "reminder"
        case .lowBattery: kind = "battery"
        }
        DiagnosticsLog.append("Proactive notice: \(kind)")
        onNotice?(ProactivePlanner.notice(for: trigger))
    }
}
