import XCTest
@testable import FreeCBT

final class CrisisDetectorTests: XCTestCase {
    func testDetectsCrisisLanguage() {
        XCTAssertTrue(CrisisDetector.containsCrisisLanguage("Sometimes I think I'd be better off dead"))
        XCTAssertTrue(CrisisDetector.containsCrisisLanguage("I want to KILL MYSELF"))
        XCTAssertTrue(CrisisDetector.containsCrisisLanguage("I don\u{2019}t want to be alive anymore"))
    }

    func testIgnoresOrdinaryLanguage() {
        XCTAssertFalse(CrisisDetector.containsCrisisLanguage("This deadline is killing me, I'm so stressed"))
        XCTAssertFalse(CrisisDetector.containsCrisisLanguage("I felt anxious before my presentation"))
    }
}

final class ContentTests: XCTestCase {
    func testDistortionIDsAreUnique() {
        XCTAssertEqual(Set(Distortion.all.map(\.id)).count, Distortion.all.count)
        XCTAssertEqual(Distortion.byID.count, Distortion.all.count)
    }

    func testEveryDistortionHasChallengeQuestions() {
        for distortion in Distortion.all {
            XCTAssertFalse(distortion.questions.isEmpty, distortion.name)
        }
    }

    func testNoEmDashesInUserFacingContent() {
        let strings = Distortion.all.flatMap { [$0.name, $0.summary, $0.example] + $0.questions }
            + [CBTPrompts.situation, CBTPrompts.thought, CBTPrompts.evidenceFor, CBTPrompts.evidenceAgainst, CBTPrompts.balanced]
        for string in strings {
            XCTAssertFalse(string.contains("\u{2014}"), string)
        }
    }
}

final class ThoughtRecordTests: XCTestCase {
    func testEmotionRoundTripAndSummary() {
        let record = ThoughtRecord(
            situation: "Boss didn't reply to my email",
            emotions: [EmotionRating(name: "Anxious", intensity: 80)],
            automaticThought: "I'm about to be fired",
            beliefBefore: 75,
            distortionIDs: ["fortune-telling", "mind-reading"],
            evidenceFor: "She's been busy",
            evidenceAgainst: "She praised my work last week",
            balancedThought: "She's probably just swamped",
            beliefAfter: 30,
            emotionsAfter: [EmotionRating(name: "Anxious", intensity: 40)]
        )

        XCTAssertEqual(record.emotions.first?.intensity, 80)
        XCTAssertEqual(record.emotionsAfter.first?.intensity, 40)
        XCTAssertEqual(record.beliefShift, 45)
        XCTAssertEqual(record.distortions.map(\.id), ["fortune-telling", "mind-reading"])
        XCTAssertTrue(record.insightSummary.contains("Thinking traps I noticed: Fortune telling, Mind reading"))
    }

    func testConversationMessagesPersistThroughEncoding() {
        let conversation = InsightConversation()
        conversation.messages = [InsightMessage(role: .user, text: "Hi"), InsightMessage(role: .assistant, text: "Hello")]
        XCTAssertEqual(conversation.messages.map(\.role), [.user, .assistant])
    }
}

final class MoodPatternTests: XCTestCase {
    private func entry(_ level: Int, _ factors: [MoodFactor], hour: Int = 9) -> MoodEntry {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)!
        return MoodEntry(date: date, level: level, factors: factors.map(\.rawValue))
    }

    func testFactorImpactComparesWithAndWithout() {
        let moods = [
            entry(5, [.exercise]), entry(4, [.exercise]),
            entry(2, []), entry(3, []),
        ]
        let impact = MoodPatterns.factorImpacts(moods: moods).first { $0.factor == .exercise }
        XCTAssertEqual(impact?.withAverage, 4.5)
        XCTAssertEqual(impact?.withoutAverage, 2.5)
        XCTAssertEqual(impact?.difference, 2.0)
    }

    func testFactorNeedsEnoughDataOnBothSides() {
        let moods = [entry(5, [.exercise]), entry(2, []), entry(3, [])]
        XCTAssertTrue(MoodPatterns.factorImpacts(moods: moods).isEmpty)
    }

    func testDayPartsBucketByHour() {
        let moods = [entry(4, [], hour: 8), entry(2, [], hour: 20), entry(3, [], hour: 1)]
        let parts = Dictionary(uniqueKeysWithValues: MoodPatterns.dayParts(moods: moods).map { ($0.label, $0.average) })
        XCTAssertEqual(parts["Morning"], 4)
        XCTAssertEqual(parts["Evening"], 2)
        XCTAssertEqual(parts["Night"], 3)
    }

    func testReflectionSummaryIsNilWithoutData() {
        XCTAssertNil(ReflectionComposer.summary(moods: [], records: [], activities: [], from: .distantPast, to: .now))
    }

    func testReflectionSummaryIncludesMoodAndFactors() {
        let moods = [entry(5, [.exercise]), entry(4, [.exercise]), entry(2, []), entry(2, [])]
        let summary = ReflectionComposer.summary(
            moods: moods, records: [], activities: [],
            from: Calendar.current.date(byAdding: .day, value: -1, to: .now)!, to: Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        )
        XCTAssertNotNil(summary)
        XCTAssertTrue(summary!.contains("Mood check-ins: 4"))
        XCTAssertTrue(summary!.contains("Mood with exercise: 4.5 vs 2.0 without"))
    }
}

final class NudgeContentTests: XCTestCase {
    func testEveryNudgeKindHasTwoWeeksOfMessages() {
        for kind in NudgeKind.allCases {
            XCTAssertGreaterThanOrEqual(kind.messages.count, NudgeScheduler.daysAhead, kind.rawValue)
        }
    }

    func testNudgeCopyHasNoEmDashesAndFitsANotification() {
        for kind in NudgeKind.allCases {
            for message in kind.messages {
                XCTAssertFalse((message.title + message.body).contains("\u{2014}"), message.title)
                XCTAssertLessThanOrEqual(message.body.count, 120, message.body)
            }
        }
    }
}
