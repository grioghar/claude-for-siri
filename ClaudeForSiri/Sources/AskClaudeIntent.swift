import AppIntents

/// The intent Siri runs. Siri asks for the question if the phrase didn't carry one,
/// sends it to Claude, and speaks the answer back.
struct AskClaudeIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Claude"
    static let description = IntentDescription("Send a question to Claude and hear the answer.")
    static let openAppWhenRun = false

    @Parameter(
        title: "Question",
        requestValueDialog: IntentDialog("What would you like to ask Claude?")
    )
    var question: String

    @Parameter(title: "Continue previous conversation", default: true)
    var continueConversation: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Ask Claude \(\.$question)") {
            \.$continueConversation
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = try await ClaudeClient.shared.ask(question, continuing: continueConversation)
        return .result(value: answer, dialog: IntentDialog(stringLiteral: answer))
    }
}

/// Clears the short-term conversation memory.
struct NewClaudeConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "New Claude Conversation"
    static let description = IntentDescription("Forget the previous exchange and start fresh.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await ConversationStore.shared.reset(ClaudeClient.voiceConversation)
        return .result(dialog: "Okay, starting a new conversation with Claude.")
    }
}

/// Registers the spoken phrases with Siri. No setup in the Shortcuts app is needed:
/// launching the app once is enough for Siri to learn them.
struct ClaudeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskClaudeIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Ask \(.applicationName) a question",
                "Talk to \(.applicationName)",
                "Hey \(.applicationName)",
            ],
            shortTitle: "Ask Claude",
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: NewClaudeConversationIntent(),
            phrases: [
                "New \(.applicationName) conversation",
                "Start over with \(.applicationName)",
            ],
            shortTitle: "New Conversation",
            systemImageName: "arrow.counterclockwise"
        )
    }
}
