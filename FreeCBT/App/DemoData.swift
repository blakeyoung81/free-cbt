#if DEBUG
import Foundation
import SwiftData

/// Sample journal data for simulator screenshots. Launch with `-demoData` (Debug builds only).
enum DemoData {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demoData") }

    @MainActor
    static func seedIfRequested(_ context: ModelContext) {
        guard isRequested else { return }
        UserDefaults.standard.set(true, forKey: StorageKeys.hasOnboarded)
        UserDefaults.standard.set(true, forKey: "nudgePromptDismissed")
        let existing = (try? context.fetchCount(FetchDescriptor<MoodEntry>())) ?? 0
        guard existing == 0 else { return }

        let calendar = Calendar.current
        let levels = [2, 3, 2, 3, 4, 3, 4, 3, 4, 5, 4, 3, 4, 4]
        let emotionSets: [[String]] = [["Anxious", "Overwhelmed"], ["Calm"], ["Sad"], ["Hopeful"], ["Content", "Grateful"], ["Frustrated"], ["Proud"]]
        let factorSets: [[MoodFactor]] = [[.work, .caffeine], [.sleptWell, .exercise], [.screens], [.outdoors, .socialTime], [.sleptWell, .healthyMeal], [.work], [.exercise, .outdoors]]

        for (offset, level) in levels.enumerated() {
            guard let day = calendar.date(byAdding: .day, value: -(levels.count - 1 - offset), to: .now),
                  let morning = calendar.date(bySettingHour: 9, minute: 12, second: 0, of: day),
                  let evening = calendar.date(bySettingHour: 20, minute: 40, second: 0, of: day)
            else { continue }
            context.insert(MoodEntry(
                date: morning, level: level,
                emotions: emotionSets[offset % emotionSets.count],
                factors: factorSets[offset % factorSets.count].map(\.rawValue)
            ))
            context.insert(MoodEntry(
                date: evening, level: min(5, level + (offset % 3 == 0 ? 1 : 0)),
                emotions: [["Calm", "Grateful"], ["Content"], ["Hopeful", "Connected"], ["Proud"]][offset % 4],
                factors: factorSets[(offset + 2) % factorSets.count].map(\.rawValue)
            ))
        }

        let records: [(Int, String, String, [String], Int, Int, String)] = [
            (1, "My manager asked to meet tomorrow without saying why.", "I'm going to get fired.", ["fortune-telling", "catastrophizing"], 75, 30,
             "A meeting isn't bad news by default. My last review was good, and I can ask what it's about."),
            (3, "A friend didn't reply to my message all day.", "She must be annoyed with me.", ["mind-reading"], 70, 25,
             "She's probably busy. We talked happily on the weekend, and I can check in tomorrow."),
            (6, "I made a typo in an email to the whole team.", "Everyone thinks I'm careless.", ["mind-reading", "magnification"], 65, 20,
             "One typo is a small, normal mistake. People are focused on their own work."),
            (9, "I skipped the gym again this week.", "I have no discipline. I always give up.", ["labeling", "overgeneralization"], 80, 40,
             "I've been tired, not lazy. I went twice last week, and a short walk still counts."),
        ]
        for (daysAgo, situation, thought, traps, before, after, balanced) in records {
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
            context.insert(ThoughtRecord(
                createdAt: date, situation: situation,
                emotions: [EmotionRating(name: "Anxious", intensity: 75)],
                automaticThought: thought, beliefBefore: before, distortionIDs: traps,
                evidenceFor: "", evidenceAgainst: "", balancedThought: balanced,
                beliefAfter: after, emotionsAfter: [EmotionRating(name: "Anxious", intensity: 35)]
            ))
        }

        let plans: [(String, ActivityCategory, Int, Int, Int?)] = [
            ("10 minute walk outside", .movement, 0, 4, nil),
            ("Call Mom", .connection, 0, 5, nil),
            ("Cook something new", .enjoyment, -2, 4, 7),
            ("Clear one small pile", .accomplishment, -3, 3, 6),
        ]
        for (title, category, dayOffset, predicted, actual) in plans {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: .now) ?? .now
            let time = calendar.date(bySettingHour: dayOffset == 0 ? 17 : 12, minute: 30, second: 0, of: day) ?? day
            let activity = PlannedActivity(title: title, category: category, scheduledFor: time, predictedEnjoyment: predicted)
            if let actual {
                activity.isDone = true
                activity.actualEnjoyment = actual
                activity.actualAccomplishment = actual
                activity.completedAt = time
            }
            context.insert(activity)
        }
        try? context.save()
    }
}
#endif
