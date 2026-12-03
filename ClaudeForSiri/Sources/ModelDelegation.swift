import AppIntents

/// Experimental: registers Claude as a model Apple Intelligence can hand requests to,
/// the same hook the built-in ChatGPT extension uses ("model delegation").
///
/// This uses an underscored AppIntents API that Apple ships in the macOS 27 SDK but
/// has not documented or opened to third parties. The system may ignore it unless the
/// app carries an entitlement only Apple can grant. The Siri phrases in
/// AskClaudeIntent.swift keep working either way.
@available(macOS 27.0, iOS 27.0, *)
@_ModelDelegationIntent
struct ClaudeModelDelegationIntent {
    static let title: LocalizedStringResource = "Claude"
    static let description = IntentDescription("Answers Siri and Apple Intelligence requests with Claude.")

    static var supportedFeatures: _ModelDelegationFeatures {
        [.systemAssistant, .writingTools, .shortcuts]
    }

    func perform(
        prompt: IntentPrompt,
        conversationIdentifier: String?,
        responseStream: IntentResponseStream<_ModelDelegationOutput>,
        configuration: _ModelDelegationConfiguration
    ) async throws -> _ModelDelegationResult {
        let conversation = conversationIdentifier ?? UUID().uuidString
        let store = ConversationStore.shared

        let (userText, system, isWritingTools) = Self.request(for: prompt, configuration: configuration)
        var history = await store.messages(for: conversation)
        history.append(["role": "user", "content": userText])

        // The stream type isn't marked Sendable, but the system expects appends
        // from the intent's task while it runs.
        nonisolated(unsafe) let output = responseStream
        output.setStatus("Asking Claude…")
        let answer = try await ClaudeClient.shared.stream(messages: history, system: system) { chunk in
            if isWritingTools {
                output.append(writingToolsOutput: chunk)
            } else {
                output.append(text: chunk)
            }
        }

        await store.append(question: userText, answer: answer, to: conversation)
        return .complete()
    }

    private static let chatSystemPrompt = """
    You are Claude, made by Anthropic, answering a request that Siri handed to you. \
    Be direct and concise. Use light formatting only when it helps.
    """

    private static let writingToolsSystemPrompt = """
    You are Claude, acting as a writing tool. Apply the instruction to the text and \
    return only the rewritten text: no preamble, no quotes, no explanation.
    """

    /// Builds the user message and system prompt for the kind of request Siri sent.
    private static func request(
        for prompt: IntentPrompt,
        configuration: _ModelDelegationConfiguration
    ) -> (text: String, system: String, writingTools: Bool) {
        switch configuration {
        case .writingTools(let config):
            let target = config.selectedText ?? config.allText ?? ""
            return ("Instruction: \(prompt.text)\n\nText:\n\(target)", writingToolsSystemPrompt, true)
        case .systemAssistant(let config):
            if let selected = config.selectedText, !selected.isEmpty {
                return ("\(prompt.text)\n\nSelected text:\n\(selected)", chatSystemPrompt, false)
            }
            return (prompt.text, chatSystemPrompt, false)
        default:
            return (prompt.text, chatSystemPrompt, false)
        }
    }
}
