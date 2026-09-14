import Foundation
import LocalAuthentication
import SwiftData
import SwiftUI
import UserNotifications

// MARK: - App lock

@Observable
@MainActor
final class AppLockManager {
    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool

    init() {
        let enabled = UserDefaults.standard.bool(forKey: StorageKeys.appLockEnabled)
        isEnabled = enabled
        isLocked = enabled
    }

    var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func setEnabled(_ enabled: Bool) async -> Bool {
        if enabled {
            guard await authenticate(reason: "Turn on App Lock for your journal") else { return false }
        }
        isEnabled = enabled
        isLocked = false
        UserDefaults.standard.set(enabled, forKey: StorageKeys.appLockEnabled)
        return true
    }

    func handle(_ phase: ScenePhase) {
        if phase == .background && isEnabled {
            isLocked = true
        }
    }

    func unlock() async {
        if await authenticate(reason: "Unlock your journal") {
            isLocked = false
        }
    }

    private func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}

struct LockScreenView: View {
    @Environment(AppLockManager.self) private var lock
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            BuddyView(pose: .shield, height: 170)
            Text("Your journal is locked")
                .font(.rounded(.title2))
                .foregroundStyle(Theme.ink)
            Spacer()
            if lock.isLocked {
                Button("Unlock with \(lock.biometryName)") {
                    Task { await lock.unlock() }
                }
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas.ignoresSafeArea())
        .task(id: scenePhase) {
            if scenePhase == .active && lock.isLocked {
                await lock.unlock()
            }
        }
    }
}

// MARK: - Reminders

enum ReminderScheduler {
    private static let identifier = "daily-check-in"

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func schedule(at time: Date) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = "A minute for you"
        content.body = "How are you feeling right now? A quick check-in can help."
        content.sound = .default

        let components = Calendar.current.dateComponents([.hour, .minute], from: time)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

// MARK: - Export

enum DataExporter {
    private struct Export: Encodable {
        struct Mood: Encodable { let date: Date; let mood: String; let emotions: [String]; let factors: [String]; let note: String }
        struct Record: Encodable {
            let date: Date; let situation: String; let emotions: [EmotionRating]; let automaticThought: String
            let beliefBefore: Int; let thinkingTraps: [String]; let evidenceFor: String; let evidenceAgainst: String
            let balancedThought: String; let beliefAfter: Int; let emotionsAfter: [EmotionRating]
        }
        struct Activity: Encodable {
            let title: String; let category: String; let scheduledFor: Date; let predictedEnjoyment: Int
            let done: Bool; let actualEnjoyment: Int?; let actualAccomplishment: Int?; let note: String
        }
        struct Session: Encodable { let title: String; let createdAt: Date; let messages: [InsightMessage] }
        struct Reflection: Encodable { let createdAt: Date; let periodStart: Date; let periodEnd: Date; let text: String }

        let exportedAt: Date
        let moods: [Mood]
        let thoughtRecords: [Record]
        let activities: [Activity]
        let insightSessions: [Session]
        let weeklyReflections: [Reflection]
    }

    @MainActor
    static func makeExportFile(context: ModelContext) throws -> URL {
        let moods = try context.fetch(FetchDescriptor<MoodEntry>(sortBy: [SortDescriptor(\.date)]))
        let records = try context.fetch(FetchDescriptor<ThoughtRecord>(sortBy: [SortDescriptor(\.createdAt)]))
        let activities = try context.fetch(FetchDescriptor<PlannedActivity>(sortBy: [SortDescriptor(\.scheduledFor)]))
        let sessions = try context.fetch(FetchDescriptor<InsightConversation>(sortBy: [SortDescriptor(\.createdAt)]))
        let reflections = try context.fetch(FetchDescriptor<WeeklyReflection>(sortBy: [SortDescriptor(\.createdAt)]))

        let export = Export(
            exportedAt: .now,
            moods: moods.map { .init(date: $0.date, mood: $0.mood.label, emotions: $0.emotions, factors: $0.factors.compactMap { MoodFactor(rawValue: $0)?.label }, note: $0.note) },
            thoughtRecords: records.map {
                .init(date: $0.createdAt, situation: $0.situation, emotions: $0.emotions, automaticThought: $0.automaticThought,
                      beliefBefore: $0.beliefBefore, thinkingTraps: $0.distortions.map(\.name), evidenceFor: $0.evidenceFor,
                      evidenceAgainst: $0.evidenceAgainst, balancedThought: $0.balancedThought, beliefAfter: $0.beliefAfter,
                      emotionsAfter: $0.emotionsAfter)
            },
            activities: activities.map {
                .init(title: $0.title, category: $0.activityCategory.label, scheduledFor: $0.scheduledFor,
                      predictedEnjoyment: $0.predictedEnjoyment, done: $0.isDone, actualEnjoyment: $0.actualEnjoyment,
                      actualAccomplishment: $0.actualAccomplishment, note: $0.note)
            },
            insightSessions: sessions.map { .init(title: $0.title, createdAt: $0.createdAt, messages: $0.messages) },
            weeklyReflections: reflections.map { .init(createdAt: $0.createdAt, periodStart: $0.periodStart, periodEnd: $0.periodEnd, text: $0.text) }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let url = FileManager.default.temporaryDirectory.appending(path: "good-thoughts-export.json")
        try encoder.encode(export).write(to: url, options: .atomic)
        return url
    }

    @MainActor
    static func deleteEverything(context: ModelContext) throws {
        try context.delete(model: MoodEntry.self)
        try context.delete(model: ThoughtRecord.self)
        try context.delete(model: PlannedActivity.self)
        try context.delete(model: InsightConversation.self)
        try context.delete(model: WeeklyReflection.self)
        try context.save()
    }
}
