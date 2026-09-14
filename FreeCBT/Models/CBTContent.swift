import Foundation

enum MoodLevel: Int, CaseIterable, Identifiable {
    case rough = 1, low, okay, good, great

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .rough: "Rough"
        case .low: "Low"
        case .okay: "Okay"
        case .good: "Good"
        case .great: "Great"
        }
    }

    var symbol: String {
        switch self {
        case .rough: "cloud.bolt.rain"
        case .low: "cloud.drizzle"
        case .okay: "cloud"
        case .good: "cloud.sun"
        case .great: "sun.max"
        }
    }
}

enum MoodFactor: String, CaseIterable, Identifiable {
    case sleptWell, exercise, outdoors, socialTime, alone, work, caffeine, alcohol, screens, healthyMeal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sleptWell: "Slept well"
        case .exercise: "Exercise"
        case .outdoors: "Time outside"
        case .socialTime: "Social time"
        case .alone: "Alone time"
        case .work: "Work stress"
        case .caffeine: "Caffeine"
        case .alcohol: "Alcohol"
        case .screens: "Lots of screens"
        case .healthyMeal: "Ate well"
        }
    }

    var symbol: String {
        switch self {
        case .sleptWell: "bed.double"
        case .exercise: "figure.run"
        case .outdoors: "tree"
        case .socialTime: "person.2"
        case .alone: "person"
        case .work: "briefcase"
        case .caffeine: "cup.and.saucer"
        case .alcohol: "wineglass"
        case .screens: "iphone"
        case .healthyMeal: "fork.knife"
        }
    }
}

enum EmotionCatalog {
    static let difficult = [
        "Anxious", "Sad", "Angry", "Ashamed", "Guilty", "Lonely",
        "Overwhelmed", "Frustrated", "Hopeless", "Hurt", "Afraid",
        "Embarrassed", "Jealous", "Irritable", "Numb",
    ]

    static let pleasant = [
        "Calm", "Content", "Hopeful", "Grateful", "Proud", "Connected", "Energized",
    ]
}

enum ActivityCategory: String, CaseIterable, Identifiable {
    case enjoyment, accomplishment, connection, movement, selfCare

    var id: String { rawValue }

    var label: String {
        switch self {
        case .enjoyment: "Enjoyment"
        case .accomplishment: "Accomplishment"
        case .connection: "Connection"
        case .movement: "Movement"
        case .selfCare: "Self-care"
        }
    }

    var symbol: String {
        switch self {
        case .enjoyment: "music.note"
        case .accomplishment: "checkmark.seal"
        case .connection: "person.2"
        case .movement: "figure.walk"
        case .selfCare: "leaf"
        }
    }

    var ideas: [String] {
        switch self {
        case .enjoyment: ["Listen to an album start to finish", "Cook something new", "Read for 20 minutes", "Watch a comfort movie"]
        case .accomplishment: ["Clear one small pile", "Reply to one email you've avoided", "Pay a bill", "Tidy one drawer"]
        case .connection: ["Text a friend a memory", "Call a family member", "Have coffee with someone", "Join a group or class"]
        case .movement: ["10 minute walk outside", "Stretch for 5 minutes", "Dance to two songs", "Take the stairs"]
        case .selfCare: ["Shower and put on fresh clothes", "Drink a glass of water", "Get to bed 30 minutes earlier", "Sit in the sun"]
        }
    }
}

struct Distortion: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let summary: String
    let example: String
    let questions: [String]

    static let byID: [String: Distortion] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func ofTheDay(_ date: Date = .now) -> Distortion {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
        return all[day % all.count]
    }

    static let all: [Distortion] = [
        Distortion(
            id: "all-or-nothing",
            name: "All-or-nothing thinking",
            symbol: "circle.lefthalf.filled",
            summary: "Seeing things in black and white, with no middle ground.",
            example: "\"If this presentation isn't perfect, I'm a total failure.\"",
            questions: [
                "Is there a middle ground between these two extremes?",
                "How would I rate this on a scale from 0 to 100 instead?",
                "Can something be partly good and partly bad at the same time?",
            ]
        ),
        Distortion(
            id: "catastrophizing",
            name: "Catastrophizing",
            symbol: "tornado",
            summary: "Jumping to the worst possible outcome and treating it as likely.",
            example: "\"My chest feels tight. Something is seriously wrong.\"",
            questions: [
                "What is the most likely outcome, not just the worst one?",
                "If the worst did happen, how would I cope?",
                "How many times have I predicted disaster and it didn't happen?",
            ]
        ),
        Distortion(
            id: "mind-reading",
            name: "Mind reading",
            symbol: "brain.head.profile",
            summary: "Assuming you know what others are thinking, usually something negative.",
            example: "\"She didn't text back. She must be annoyed with me.\"",
            questions: [
                "What evidence do I have about what they're actually thinking?",
                "What are three other explanations for their behavior?",
                "Could I ask them instead of guessing?",
            ]
        ),
        Distortion(
            id: "fortune-telling",
            name: "Fortune telling",
            symbol: "sparkle.magnifyingglass",
            summary: "Predicting the future negatively as if it's already decided.",
            example: "\"I'll never find a job I like.\"",
            questions: [
                "Can I really know how this will turn out?",
                "What would I need to see to believe a different outcome is possible?",
                "What happened the last time I made a prediction like this?",
            ]
        ),
        Distortion(
            id: "overgeneralization",
            name: "Overgeneralization",
            symbol: "arrow.triangle.branch",
            summary: "Treating one event as a never-ending pattern.",
            example: "\"I got rejected again. This always happens to me.\"",
            questions: [
                "Are there times this didn't happen?",
                "Am I using words like always, never, or everyone?",
                "Is one example enough to prove a rule?",
            ]
        ),
        Distortion(
            id: "labeling",
            name: "Labeling",
            symbol: "tag",
            summary: "Attaching a harsh global label to yourself or others based on one action.",
            example: "\"I forgot the meeting. I'm such an idiot.\"",
            questions: [
                "Am I describing a behavior or judging a whole person?",
                "Would I call a friend this for doing the same thing?",
                "What's a more accurate way to describe what happened?",
            ]
        ),
        Distortion(
            id: "should-statements",
            name: "Should statements",
            symbol: "exclamationmark.bubble",
            summary: "Holding rigid rules about how you or others must behave.",
            example: "\"I should be over this by now.\"",
            questions: [
                "Where did this rule come from, and is it realistic?",
                "What happens if I replace should with would like to?",
                "Would I hold someone I love to this same rule?",
            ]
        ),
        Distortion(
            id: "emotional-reasoning",
            name: "Emotional reasoning",
            symbol: "heart.text.square",
            summary: "Believing something is true because it feels true.",
            example: "\"I feel like a burden, so I must be one.\"",
            questions: [
                "Are my feelings facts, or reactions to my thoughts?",
                "What would I conclude if I only looked at the evidence?",
                "Have I felt this strongly before and been wrong?",
            ]
        ),
        Distortion(
            id: "discounting-positive",
            name: "Discounting the positive",
            symbol: "minus.circle",
            summary: "Dismissing good things as if they don't count.",
            example: "\"They only complimented me to be nice.\"",
            questions: [
                "What would it mean if this positive thing did count?",
                "Would I dismiss this if it happened to a friend?",
                "What am I leaving out of the picture?",
            ]
        ),
        Distortion(
            id: "mental-filter",
            name: "Mental filter",
            symbol: "camera.filters",
            summary: "Focusing on one negative detail and ignoring everything else.",
            example: "\"The whole day was ruined because of one awkward comment.\"",
            questions: [
                "What else happened that I'm not paying attention to?",
                "If I zoom out, what does the full picture look like?",
                "Is this one detail really the whole story?",
            ]
        ),
        Distortion(
            id: "personalization",
            name: "Personalization",
            symbol: "person.crop.circle.badge.exclamationmark",
            summary: "Blaming yourself for things that aren't fully in your control.",
            example: "\"The team missed the deadline. It's all my fault.\"",
            questions: [
                "What other factors played a part?",
                "How much of this was actually in my control?",
                "Would I blame someone else this much in my position?",
            ]
        ),
        Distortion(
            id: "magnification",
            name: "Magnifying or minimizing",
            symbol: "plus.magnifyingglass",
            summary: "Blowing mistakes out of proportion while shrinking strengths.",
            example: "\"My one typo matters more than the rest of the report.\"",
            questions: [
                "How much will this matter in a week? In a year?",
                "Am I giving my strengths the same weight as my mistakes?",
                "How would an outside observer size this up?",
            ]
        ),
    ]
}

enum CBTPrompts {
    static let situation = "Where were you, who was there, and what happened? Stick to the facts, like a camera would record it."
    static let thought = "Try to catch the exact words, even if they seem extreme. \"I'm going to mess this up.\""
    static let evidenceFor = "What facts support this thought? Only include things that would hold up in court."
    static let evidenceAgainst = "What facts don't fit this thought? What would you tell a friend who had it?"
    static let balanced = "Taking all the evidence into account, what's a fairer, more realistic way to see this?"

    static let balancedHelpers = [
        "What would I say to a friend in this exact situation?",
        "What is a more balanced way to say this that I can actually believe?",
        "What can I do right now that would help, even a little?",
    ]
}

enum CrisisDetector {
    private static let phrases = [
        "kill myself", "killing myself", "suicide", "suicidal", "end my life",
        "ending my life", "want to die", "wanna die", "self harm", "self-harm",
        "hurt myself", "hurting myself", "cut myself", "cutting myself", "overdose",
        "no reason to live", "better off dead", "better off without me", "end it all",
        "don't want to be alive", "dont want to be alive", "take my own life",
    ]

    static func containsCrisisLanguage(_ text: String) -> Bool {
        let normalized = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        return phrases.contains { normalized.contains($0) }
    }
}
