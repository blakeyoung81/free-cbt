import Foundation
import SwiftData

struct EmotionRating: Codable, Hashable, Identifiable {
    var name: String
    var intensity: Int

    var id: String { name }
}

@Model
final class MoodEntry {
    var id: UUID
    var date: Date
    var level: Int
    var emotions: [String]
    var note: String
    /// Mood factors (sleep, exercise, ...) tagged at check-in. An Insight feature.
    var factors: [String] = []

    init(date: Date = .now, level: Int, emotions: [String] = [], note: String = "", factors: [String] = []) {
        self.id = UUID()
        self.date = date
        self.level = level
        self.emotions = emotions
        self.note = note
        self.factors = factors
    }

    var mood: MoodLevel { MoodLevel(rawValue: level) ?? .okay }
}

@Model
final class ThoughtRecord {
    var id: UUID
    var createdAt: Date
    var situation: String
    var emotionsData: Data
    var automaticThought: String
    var beliefBefore: Int
    var distortionIDs: [String]
    var evidenceFor: String
    var evidenceAgainst: String
    var balancedThought: String
    var beliefAfter: Int
    var emotionsAfterData: Data

    init(
        createdAt: Date = .now,
        situation: String,
        emotions: [EmotionRating],
        automaticThought: String,
        beliefBefore: Int,
        distortionIDs: [String],
        evidenceFor: String,
        evidenceAgainst: String,
        balancedThought: String,
        beliefAfter: Int,
        emotionsAfter: [EmotionRating]
    ) {
        self.id = UUID()
        self.createdAt = createdAt
        self.situation = situation
        self.emotionsData = (try? JSONEncoder().encode(emotions)) ?? Data()
        self.automaticThought = automaticThought
        self.beliefBefore = beliefBefore
        self.distortionIDs = distortionIDs
        self.evidenceFor = evidenceFor
        self.evidenceAgainst = evidenceAgainst
        self.balancedThought = balancedThought
        self.beliefAfter = beliefAfter
        self.emotionsAfterData = (try? JSONEncoder().encode(emotionsAfter)) ?? Data()
    }

    var emotions: [EmotionRating] {
        (try? JSONDecoder().decode([EmotionRating].self, from: emotionsData)) ?? []
    }

    var emotionsAfter: [EmotionRating] {
        (try? JSONDecoder().decode([EmotionRating].self, from: emotionsAfterData)) ?? []
    }

    var distortions: [Distortion] {
        distortionIDs.compactMap { Distortion.byID[$0] }
    }

    var beliefShift: Int { beliefBefore - beliefAfter }

    /// Plain-text summary used when the user shares a record with Insight.
    var insightSummary: String {
        var lines: [String] = []
        lines.append("Situation: \(situation)")
        if !emotions.isEmpty {
            lines.append("Emotions: " + emotions.map { "\($0.name) \($0.intensity)%" }.joined(separator: ", "))
        }
        lines.append("Automatic thought: \(automaticThought) (believed \(beliefBefore)%)")
        if !distortions.isEmpty {
            lines.append("Thinking traps I noticed: " + distortions.map(\.name).joined(separator: ", "))
        }
        if !evidenceFor.isEmpty { lines.append("Evidence for: \(evidenceFor)") }
        if !evidenceAgainst.isEmpty { lines.append("Evidence against: \(evidenceAgainst)") }
        if !balancedThought.isEmpty { lines.append("Balanced thought: \(balancedThought)") }
        lines.append("Belief in the original thought now: \(beliefAfter)%")
        if !emotionsAfter.isEmpty {
            lines.append("Emotions now: " + emotionsAfter.map { "\($0.name) \($0.intensity)%" }.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }
}

@Model
final class PlannedActivity {
    var id: UUID
    var title: String
    var category: String
    var scheduledFor: Date
    var predictedEnjoyment: Int
    var isDone: Bool
    var actualEnjoyment: Int?
    var actualAccomplishment: Int?
    var note: String
    var completedAt: Date?

    init(title: String, category: ActivityCategory, scheduledFor: Date, predictedEnjoyment: Int) {
        self.id = UUID()
        self.title = title
        self.category = category.rawValue
        self.scheduledFor = scheduledFor
        self.predictedEnjoyment = predictedEnjoyment
        self.isDone = false
        self.actualEnjoyment = nil
        self.actualAccomplishment = nil
        self.note = ""
        self.completedAt = nil
    }

    var activityCategory: ActivityCategory { ActivityCategory(rawValue: category) ?? .enjoyment }
}

struct InsightMessage: Codable, Hashable, Identifiable {
    enum Role: String, Codable {
        case user, assistant
    }

    var id: UUID = UUID()
    var role: Role
    var text: String
    var date: Date = .now
}

@Model
final class InsightConversation {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var messagesData: Data
    var flaggedCrisis: Bool

    init(title: String = "New session") {
        self.id = UUID()
        self.title = title
        self.createdAt = .now
        self.updatedAt = .now
        self.messagesData = Data()
        self.flaggedCrisis = false
    }

    var messages: [InsightMessage] {
        get { (try? JSONDecoder().decode([InsightMessage].self, from: messagesData)) ?? [] }
        set {
            messagesData = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = .now
        }
    }
}

/// An AI-written reflection on a stretch of journal activity. An Insight feature.
@Model
final class WeeklyReflection {
    var id: UUID
    var createdAt: Date
    var periodStart: Date
    var periodEnd: Date
    var text: String

    init(periodStart: Date, periodEnd: Date, text: String) {
        self.id = UUID()
        self.createdAt = .now
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.text = text
    }
}
