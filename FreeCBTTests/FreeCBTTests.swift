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
