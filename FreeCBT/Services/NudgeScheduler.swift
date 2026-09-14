import Foundation
import UserNotifications

/// Buddy's gentle local notifications: movement reminders and healthy-mindset nudges.
/// iOS repeating triggers can't rotate their text, so we schedule the next two weeks of
/// one-off notifications and top them up whenever the app becomes active.
enum NudgeKind: String, CaseIterable, Identifiable {
    case movement
    case mindset

    var id: String { rawValue }

    var title: String {
        switch self {
        case .movement: "Move your body"
        case .mindset: "Good thoughts"
        }
    }

    var settingsDescription: String {
        switch self {
        case .movement: "A daily nudge to walk, stretch, or work out. Movement is one of the best mood lifters."
        case .mindset: "A daily reminder of a healthy way to think: self-compassion, gratitude, and balanced thinking."
        }
    }

    var symbol: String {
        switch self {
        case .movement: "figure.walk"
        case .mindset: "sun.max"
        }
    }

    var enabledKey: String { "nudge.\(rawValue).enabled" }
    var timeKey: String { "nudge.\(rawValue).time" }

    var defaultHour: Int {
        switch self {
        case .movement: 17
        case .mindset: 9
        }
    }

    var identifierPrefix: String { "nudge-\(rawValue)-" }

    var messages: [(title: String, body: String)] {
        switch self {
        case .movement:
            [
                ("Buddy's stretching", "Stand up, reach for the ceiling, and take three slow breaths. Your body will thank you."),
                ("A 10 minute walk?", "Even a short walk can lift your mood. Fresh air counts double."),
                ("Movement break", "Put on one song you love and move however feels good."),
                ("Tiny workout", "10 squats, 10 wall push-ups, 30 seconds of marching in place. Done."),
                ("Get outside", "Step outside for five minutes. Notice three things you can see."),
                ("Your body is on your side", "Movement helps your brain handle stress. What's one way you can move today?"),
                ("Stretch it out", "Roll your shoulders, loosen your neck, and unclench your jaw."),
                ("Workout reminder", "No need to go hard. Something is always better than nothing."),
                ("Take the long way", "Park farther away, take the stairs, or walk while you take a call."),
                ("Buddy's challenge", "Can you get 2,000 steps before dinner? Start with the first 100."),
                ("Shake off the day", "A quick walk can reset a stressful afternoon. Want to try?"),
                ("Move with a friend", "Invite someone for a walk. Connection and movement in one go."),
                ("Low energy?", "Try five minutes of gentle movement and check in with how you feel after."),
                ("Dance break", "Nobody's watching. Two songs, full volume, go."),
            ]
        case .mindset:
            [
                ("Thoughts aren't facts", "If a harsh thought shows up today, try asking: what's the evidence?"),
                ("Talk to yourself like a friend", "What would you say to someone you love who's having your day?"),
                ("Notice one good thing", "Before bed, name one thing that went okay today. Small counts."),
                ("Progress, not perfection", "Doing something imperfectly still moves you forward."),
                ("Feelings pass", "Emotions are like weather. This one will shift too."),
                ("Catch the word \"should\"", "Try swapping \"I should\" for \"I'd like to\" and notice the difference."),
                ("You've handled hard days before", "Think of one tough moment you got through. You're more capable than it feels."),
                ("One thing at a time", "Overwhelmed? Pick the smallest next step and just do that."),
                ("Gratitude check", "Name three things you're grateful for, even tiny ones like a warm drink."),
                ("It's okay to rest", "Rest isn't laziness. It's how you recharge to keep going."),
                ("Zoom out", "Will this matter in a week? A month? A year?"),
                ("Kindness counts", "Do one small kind thing for someone today, including yourself."),
                ("Middle ground", "When things feel all good or all bad, look for the shades of gray."),
                ("Buddy believes in you", "You don't have to feel ready to take a small step. Action builds motivation."),
            ]
        }
    }
}

enum NudgeScheduler {
    static let daysAhead = 14

    static func isEnabled(_ kind: NudgeKind) -> Bool {
        UserDefaults.standard.bool(forKey: kind.enabledKey)
    }

    static func time(for kind: NudgeKind) -> Date {
        let stored = UserDefaults.standard.double(forKey: kind.timeKey)
        if stored != 0 { return Date(timeIntervalSinceReferenceDate: stored) }
        return Calendar.current.date(bySettingHour: kind.defaultHour, minute: 0, second: 0, of: .now) ?? .now
    }

    static func setTime(_ date: Date, for kind: NudgeKind) {
        UserDefaults.standard.set(date.timeIntervalSinceReferenceDate, forKey: kind.timeKey)
    }

    /// Enables a nudge after asking for permission. Returns false if notifications are denied.
    static func enable(_ kind: NudgeKind) async -> Bool {
        guard await ReminderScheduler.requestAuthorization() else {
            UserDefaults.standard.set(false, forKey: kind.enabledKey)
            return false
        }
        UserDefaults.standard.set(true, forKey: kind.enabledKey)
        await reschedule(kind)
        return true
    }

    static func disable(_ kind: NudgeKind) async {
        UserDefaults.standard.set(false, forKey: kind.enabledKey)
        await removePending(kind)
    }

    /// Tops up every enabled nudge. Call when the app becomes active.
    static func refreshAll() async {
        for kind in NudgeKind.allCases where isEnabled(kind) {
            await reschedule(kind)
        }
    }

    static func reschedule(_ kind: NudgeKind) async {
        await removePending(kind)
        guard isEnabled(kind) else { return }

        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        let timeParts = calendar.dateComponents([.hour, .minute], from: time(for: kind))
        let messages = kind.messages
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: .now) ?? 0

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: .now) else { continue }
            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = timeParts.hour
            components.minute = timeParts.minute
            guard let fireDate = calendar.date(from: components), fireDate > .now else { continue }

            let message = messages[(dayOfYear + offset) % messages.count]
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default
            content.threadIdentifier = kind.rawValue

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let identifier = kind.identifierPrefix + "\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    private static func removePending(_ kind: NudgeKind) async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(kind.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}
