import Foundation

enum ClaudeError: LocalizedError {
    case missingAPIKey
    case http(Int, String)
    case refused
    case empty

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Claude isn't set up yet. Open Claude for Siri and paste your Anthropic API key."
        case .http(let code, let message):
            return "Claude returned an error, \(code). \(message)"
        case .refused:
            return "Claude declined to answer that one."
        case .empty:
            return "Claude didn't return an answer."
        }
    }
}

typealias Message = [String: String]

/// Minimal streaming Messages API client over raw HTTP (there is no official Swift SDK).
actor ClaudeClient {
    static let shared = ClaudeClient()

    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    static let spokenSystemPrompt = """
    You are Claude, answering through Siri. Your reply will be read aloud by a speech \
    synthesizer, so write plain conversational sentences: no markdown, no bullet points, \
    no headings, no code blocks, no URLs, no emoji. Keep answers short (usually one to \
    three sentences) unless the person explicitly asks for detail. Spell out symbols and \
    abbreviations the way a person would say them.
    """

    /// Used by the "Ask Claude for Siri" App Shortcut: one spoken question, one spoken answer.
    func ask(_ question: String, continuing: Bool) async throws -> String {
        let store = ConversationStore.shared
        if !continuing { await store.reset(Self.voiceConversation) }
        var history = await store.messages(for: Self.voiceConversation)
        history.append(["role": "user", "content": question])

        let answer = try await stream(messages: history, system: Self.spokenSystemPrompt) { _ in }
        await store.append(question: question, answer: answer, to: Self.voiceConversation)
        return answer
    }

    static let voiceConversation = "voice"

    /// Sends a request with `stream: true` and calls `onText` with each text delta.
    /// Returns the full text when the stream ends.
    func stream(
        messages: [Message],
        system: String,
        onText: @Sendable (String) async -> Void
    ) async throws -> String {
        guard let apiKey = Keychain.read(), !apiKey.isEmpty else { throw ClaudeError.missingAPIKey }
        let settings = Settings.current

        let body: [String: Any] = [
            "model": settings.model,
            "max_tokens": 16000,
            "stream": true,
            "system": system,
            "output_config": ["effort": settings.effort],
            "fallbacks": "default",
            "messages": messages,
        ]

        var request = URLRequest(url: endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0

        guard status == 200 else {
            var raw = Data()
            for try await byte in bytes { raw.append(byte) }
            let json = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any]
            let message = (json?["error"] as? [String: Any])?["message"] as? String ?? "Unknown error."
            throw ClaudeError.http(status, message)
        }

        var text = ""
        var stopReason: String?
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let data = payload.data(using: .utf8),
                  let event = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            else { continue }

            switch event["type"] as? String {
            case "content_block_delta":
                if let delta = event["delta"] as? [String: Any],
                   delta["type"] as? String == "text_delta",
                   let chunk = delta["text"] as? String {
                    text += chunk
                    await onText(chunk)
                }
            case "message_delta":
                if let delta = event["delta"] as? [String: Any] {
                    stopReason = delta["stop_reason"] as? String ?? stopReason
                }
            case "error":
                let message = (event["error"] as? [String: Any])?["message"] as? String ?? "Stream error."
                throw ClaudeError.http(status, message)
            default:
                break
            }
        }

        if stopReason == "refusal" && text.isEmpty { throw ClaudeError.refused }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ClaudeError.empty }
        return trimmed
    }
}

/// Keeps recent exchanges per conversation so follow-ups have context.
/// A conversation is forgotten after a few minutes of silence.
actor ConversationStore {
    static let shared = ConversationStore()

    private struct Conversation {
        var messages: [Message] = []
        var lastActivity = Date.distantPast
    }

    private var conversations: [String: Conversation] = [:]
    private let expiry: TimeInterval = 5 * 60
    private let maxExchanges = 10

    func messages(for id: String) -> [Message] {
        guard let convo = conversations[id] else { return [] }
        if Date().timeIntervalSince(convo.lastActivity) > expiry {
            conversations[id] = nil
            return []
        }
        return convo.messages
    }

    func append(question: String, answer: String, to id: String) {
        var convo = conversations[id] ?? Conversation()
        convo.messages.append(["role": "user", "content": question])
        convo.messages.append(["role": "assistant", "content": answer])
        if convo.messages.count > maxExchanges * 2 {
            convo.messages.removeFirst(convo.messages.count - maxExchanges * 2)
        }
        convo.lastActivity = Date()
        conversations[id] = convo
    }

    func reset(_ id: String) {
        conversations[id] = nil
    }
}
