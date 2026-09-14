import Foundation

/// Streams replies from the `insight-chat` Supabase edge function.
struct InsightService {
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

        let transactionJWS: String
        let messages: [Message]

        enum CodingKeys: String, CodingKey {
            case transactionJWS = "transaction_jws"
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

    func streamReply(to messages: [InsightMessage], transactionJWS: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let trimmed = Array(messages.suffix(Self.maxTurns)).drop(while: { $0.role != .user })
                    let body = RequestBody(
                        transactionJWS: transactionJWS,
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
