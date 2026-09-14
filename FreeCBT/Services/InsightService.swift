import Foundation

/// Streams replies from the `insight-chat` Supabase edge function.
struct InsightService {
    enum Mode: String {
        /// Conversational CBT guide.
        case chat
        /// One-shot written reflection on a summary of recent journal activity.
        case reflection
    }

    /// Proof of an active Insight subscription. The server accepts either.
    struct Credentials {
        var transactionJWS: String?
        var revenueCatAppUserID: String?

        var isEmpty: Bool { transactionJWS == nil && revenueCatAppUserID == nil }

        @MainActor
        init(store: StoreManager) {
            transactionJWS = store.activeTransactionJWS
            revenueCatAppUserID = store.isSubscribed ? store.revenueCatAppUserID : nil
        }
    }

    enum InsightError: LocalizedError, Equatable {
        case subscriptionRequired
        case dailyLimitReached
        case unavailable(String)
        case network

        var errorDescription: String? {
            switch self {
            case .subscriptionRequired:
                "Your Insight subscription couldn't be confirmed. Try restoring purchases in Settings."
            case .dailyLimitReached:
                "You've reached today's Insight limit. It resets at midnight UTC. Your free tools are always available."
            case .unavailable(let message):
                message
            case .network:
                "Couldn't connect. Check your connection and try again."
            }
        }
    }

    private struct RequestBody: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }

        let mode: String
        let transactionJWS: String?
        let revenueCatAppUserID: String?
        let messages: [Message]

        enum CodingKeys: String, CodingKey {
            case mode
            case transactionJWS = "transaction_jws"
            case revenueCatAppUserID = "revenuecat_app_user_id"
            case messages
        }
    }

    private struct StreamEvent: Decodable {
        let type: String
        let text: String?
        let message: String?
    }

    private struct ErrorBody: Decodable {
        let error: String?
        let message: String?
    }

    /// Most recent turns sent to the model. Older context stays on device.
    static let maxTurns = 40

    func streamReply(
        to messages: [InsightMessage],
        credentials: Credentials,
        mode: Mode = .chat
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !credentials.isEmpty else { throw InsightError.subscriptionRequired }

                    let trimmed = Array(messages.suffix(Self.maxTurns)).drop(while: { $0.role != .user })
                    let body = RequestBody(
                        mode: mode.rawValue,
                        transactionJWS: credentials.transactionJWS,
                        revenueCatAppUserID: credentials.revenueCatAppUserID,
                        messages: trimmed.map { .init(role: $0.role.rawValue, content: $0.text) }
                    )

                    var request = URLRequest(url: AppConfig.insightFunctionURL)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 180
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    request.setValue(AppConfig.supabasePublishableKey, forHTTPHeaderField: "apikey")
                    request.httpBody = try JSONEncoder().encode(body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw InsightError.network }

                    guard http.statusCode == 200 else {
                        var raw = ""
                        for try await line in bytes.lines { raw += line }
                        throw Self.error(status: http.statusCode, body: raw)
                    }

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard line.hasPrefix("data:") else { continue }
                        let json = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        guard let data = json.data(using: .utf8),
                              let event = try? JSONDecoder().decode(StreamEvent.self, from: data)
                        else { continue }

                        switch event.type {
                        case "text":
                            if let text = event.text { continuation.yield(text) }
                        case "error":
                            throw InsightError.unavailable(event.message ?? "Insight is unavailable right now. Please try again.")
                        default:
                            continue
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let error as URLError {
                    continuation.finish(throwing: error.code == .cancelled ? CancellationError() : InsightError.network)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func error(status: Int, body: String) -> InsightError {
        let decoded = body.data(using: .utf8).flatMap { try? JSONDecoder().decode(ErrorBody.self, from: $0) }
        switch status {
        case 401, 402, 403:
            return .subscriptionRequired
        case 429:
            return .dailyLimitReached
        default:
            return .unavailable(decoded?.message ?? "Insight is unavailable right now. Please try again.")
        }
    }
}

/// Builds the plain-text journal summary sent for a weekly reflection.
/// Only aggregates and the user's own short entries are included, never Insight chats.
enum ReflectionComposer {
    static func summary(
        moods: [MoodEntry],
        records: [ThoughtRecord],
        activities: [PlannedActivity],
        from start: Date,
        to end: Date
    ) -> String? {
        let moods = moods.filter { $0.date >= start && $0.date <= end }
        let records = records.filter { $0.createdAt >= start && $0.createdAt <= end }
        let activities = activities.filter { $0.isDone && ($0.completedAt ?? $0.scheduledFor) >= start && ($0.completedAt ?? $0.scheduledFor) <= end }
        guard !moods.isEmpty || !records.isEmpty || !activities.isEmpty else { return nil }

        var lines: [String] = []
        let range = "\(start.formatted(date: .abbreviated, time: .omitted)) to \(end.formatted(date: .abbreviated, time: .omitted))"
        lines.append("Journal summary for \(range).")

        if !moods.isEmpty {
            let average = Double(moods.map(\.level).reduce(0, +)) / Double(moods.count)
            lines.append("\nMood check-ins: \(moods.count), average \(String(format: "%.1f", average)) on a 1 (rough) to 5 (great) scale.")
            let byDay = Dictionary(grouping: moods) { Calendar.current.startOfDay(for: $0.date) }
                .sorted { $0.key < $1.key }
                .map { day, entries in
                    let avg = Double(entries.map(\.level).reduce(0, +)) / Double(entries.count)
                    return "\(day.formatted(.dateTime.weekday(.abbreviated))) \(String(format: "%.1f", avg))"
                }
            lines.append("Daily averages: " + byDay.joined(separator: ", "))

            let emotionCounts = moods.flatMap(\.emotions).reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
            if !emotionCounts.isEmpty {
                lines.append("Emotions tagged: " + emotionCounts.sorted { $0.value > $1.value }.prefix(8).map { "\($0.key) x\($0.value)" }.joined(separator: ", "))
            }
            for insight in MoodPatterns.factorImpacts(moods: moods).prefix(4) {
                lines.append("Mood with \(insight.factor.label.lowercased()): \(String(format: "%.1f", insight.withAverage)) vs \(String(format: "%.1f", insight.withoutAverage)) without (\(insight.withCount) check-ins).")
            }
            let notes = moods.map(\.note).filter { !$0.isEmpty }.suffix(5)
            if !notes.isEmpty {
                lines.append("Recent check-in notes: " + notes.map { "\"\(String($0.prefix(160)))\"" }.joined(separator: "; "))
            }
        }

        if !records.isEmpty {
            lines.append("\nThought records: \(records.count).")
            for record in records.suffix(6) {
                var line = "- Thought: \"\(String(record.automaticThought.prefix(160)))\" (belief \(record.beliefBefore)% to \(record.beliefAfter)%)"
                if !record.distortions.isEmpty { line += ", traps: " + record.distortions.map(\.name).joined(separator: ", ") }
                if !record.balancedThought.isEmpty { line += ", balanced thought: \"\(String(record.balancedThought.prefix(160)))\"" }
                lines.append(line)
            }
        }

        if !activities.isEmpty {
            let predicted = Double(activities.map(\.predictedEnjoyment).reduce(0, +)) / Double(activities.count)
            let actual = Double(activities.compactMap(\.actualEnjoyment).reduce(0, +)) / Double(activities.count)
            lines.append("\nCompleted activities: \(activities.count). Expected enjoyment \(String(format: "%.1f", predicted))/10, actual \(String(format: "%.1f", actual))/10.")
            lines.append("Activities: " + activities.suffix(8).map(\.title).joined(separator: ", "))
        }

        return lines.joined(separator: "\n")
    }
}

/// Local mood analytics used by Trends (Insight) and reflections.
enum MoodPatterns {
    struct FactorImpact: Identifiable {
        let factor: MoodFactor
        let withAverage: Double
        let withoutAverage: Double
        let withCount: Int

        var id: String { factor.id }
        var difference: Double { withAverage - withoutAverage }
    }

    struct DayPart: Identifiable {
        let label: String
        let average: Double
        let count: Int

        var id: String { label }
    }

    /// Mood average on check-ins tagged with each factor vs. untagged check-ins.
    /// Needs at least 2 check-ins on each side to report a factor.
    static func factorImpacts(moods: [MoodEntry]) -> [FactorImpact] {
        MoodFactor.allCases.compactMap { factor in
            let with = moods.filter { $0.factors.contains(factor.rawValue) }
            let without = moods.filter { !$0.factors.contains(factor.rawValue) }
            guard with.count >= 2, without.count >= 2 else { return nil }
            return FactorImpact(
                factor: factor,
                withAverage: average(with),
                withoutAverage: average(without),
                withCount: with.count
            )
        }
        .sorted { abs($0.difference) > abs($1.difference) }
    }

    static func dayParts(moods: [MoodEntry]) -> [DayPart] {
        let parts: [(String, Range<Int>)] = [("Morning", 5..<12), ("Afternoon", 12..<17), ("Evening", 17..<22), ("Night", 22..<29)]
        return parts.compactMap { label, hours in
            let matching = moods.filter {
                var hour = Calendar.current.component(.hour, from: $0.date)
                if hour < 5 { hour += 24 }
                return hours.contains(hour)
            }
            guard !matching.isEmpty else { return nil }
            return DayPart(label: label, average: average(matching), count: matching.count)
        }
    }

    private static func average(_ moods: [MoodEntry]) -> Double {
        Double(moods.map(\.level).reduce(0, +)) / Double(max(moods.count, 1))
    }
}
