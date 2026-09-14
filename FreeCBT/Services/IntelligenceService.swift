import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Free, on-device helpers powered by Apple Intelligence (iOS 26+ on supported devices).
/// Nothing leaves the phone. Every helper degrades to hidden UI when the model is unavailable.
enum OnDeviceIntelligence {
    enum Availability: Equatable {
        case available
        case notEnabled
        case notReady
        case unsupported
    }

    enum HelperError: LocalizedError {
        case unavailable
        case declined
        case failed

        var errorDescription: String? {
            switch self {
            case .unavailable: "Apple Intelligence isn't available on this device."
            case .declined: "Buddy couldn't help with this one. Try writing it in your own words."
            case .failed: "Something went wrong. Please try again."
            }
        }
    }

    struct TrapSuggestion: Hashable {
        let distortionID: String
        let reason: String
    }

    static var availability: Availability {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { return .unsupported }
        switch SystemLanguageModel.default.availability {
        case .available: return .available
        case .unavailable(.appleIntelligenceNotEnabled): return .notEnabled
        case .unavailable(.modelNotReady): return .notReady
        case .unavailable: return .unsupported
        }
        #else
        return .unsupported
        #endif
    }

    static var isAvailable: Bool { availability == .available }

    private static let instructions = """
    You help someone practice cognitive behavioral therapy (CBT) skills in a self-help journaling app. \
    Be warm, brief, and non-judgmental. Never diagnose, never give medical advice, and never dismiss feelings. \
    Write in plain language, in second person where natural. Do not use em dashes.
    """

    // MARK: Helpers

    static func suggestThinkingTraps(thought: String, situation: String) async throws -> [TrapSuggestion] {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { throw HelperError.unavailable }
        let catalog = Distortion.all.map { "\($0.id): \($0.name). \($0.summary)" }.joined(separator: "\n")
        let prompt = """
        Situation: \(situation)
        Automatic thought: \(thought)

        Which of these thinking traps might be present in the automatic thought? Pick at most 3, only ones that clearly fit.
        \(catalog)
        """
        let result: TrapAnalysis = try await run(prompt: prompt, generating: TrapAnalysis.self)
        let valid = Set(Distortion.all.map(\.id))
        return result.traps
            .filter { valid.contains($0.id) }
            .prefix(3)
            .map { TrapSuggestion(distortionID: $0.id, reason: $0.reason) }
        #else
        throw HelperError.unavailable
        #endif
    }

    static func suggestBalancedThoughts(
        thought: String, situation: String, evidenceFor: String, evidenceAgainst: String
    ) async throws -> [String] {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { throw HelperError.unavailable }
        let prompt = """
        Situation: \(situation)
        Automatic thought: \(thought)
        Evidence for: \(evidenceFor.isEmpty ? "(none written)" : evidenceFor)
        Evidence against: \(evidenceAgainst.isEmpty ? "(none written)" : evidenceAgainst)

        Write 3 different balanced alternative thoughts this person could genuinely believe. \
        Each should acknowledge the feeling, weigh the evidence fairly, and be one or two short sentences in first person.
        """
        let result: BalancedThoughts = try await run(prompt: prompt, generating: BalancedThoughts.self)
        return Array(result.thoughts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3))
        #else
        throw HelperError.unavailable
        #endif
    }

    static func suggestEmotions(note: String) async throws -> [String] {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { throw HelperError.unavailable }
        let options = (EmotionCatalog.difficult + EmotionCatalog.pleasant).joined(separator: ", ")
        let prompt = """
        Journal note: \(note)

        Which emotions from this list does the note most likely express? Pick 1 to 3.
        \(options)
        """
        let result: EmotionGuess = try await run(prompt: prompt, generating: EmotionGuess.self)
        let valid = Set(EmotionCatalog.difficult + EmotionCatalog.pleasant)
        return Array(result.emotions.filter { valid.contains($0) }.prefix(3))
        #else
        throw HelperError.unavailable
        #endif
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func run<Content: Generable>(prompt: String, generating type: Content.Type) async throws -> Content {
        let session = LanguageModelSession(instructions: instructions)
        do {
            return try await session.respond(to: prompt, generating: type).content
        } catch let error as LanguageModelSession.GenerationError {
            if case .guardrailViolation = error { throw HelperError.declined }
            throw HelperError.failed
        } catch {
            throw HelperError.failed
        }
    }
    #endif
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct TrapAnalysis {
    @Generable
    struct Trap {
        @Guide(description: "The thinking trap id, exactly as written in the list")
        var id: String
        @Guide(description: "One short, kind sentence explaining how the thought shows this pattern")
        var reason: String
    }

    @Guide(description: "Zero to three thinking traps that clearly fit", .maximumCount(3))
    var traps: [Trap]
}

@available(iOS 26.0, *)
@Generable
struct BalancedThoughts {
    @Guide(description: "Three distinct balanced thoughts in first person", .count(3))
    var thoughts: [String]
}

@available(iOS 26.0, *)
@Generable
struct EmotionGuess {
    @Guide(description: "One to three emotion names copied exactly from the list", .maximumCount(3))
    var emotions: [String]
}
#endif
