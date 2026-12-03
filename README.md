# Claude for Siri

A small macOS app that lets Siri talk to Claude. The app registers App Intents
(App Shortcuts), so Siri knows the phrases as soon as the app has been launched once.
You don't have to build anything in the Shortcuts app.

<p align="center"><img src="docs/screenshot.jpg" alt="The Claude for Siri setup window: API key, model and effort pickers, a test button, and the Siri phrases" width="460"></p>

## How it works

```
"Hey Siri, ask Claude for Siri"  →  Siri: "What would you like to ask Claude?"
        →  AskClaudeIntent  →  POST https://api.anthropic.com/v1/messages
        →  Siri reads the answer aloud (and returns it as text for Shortcuts)
```

- **`AskClaudeIntent`** takes a question, sends it to Claude, and returns the answer as a
  spoken dialog and as a string value, so you can chain it in your own Shortcuts.
- **Follow-ups work.** The last 10 exchanges stay in memory for 5 minutes, so "and what
  about the weekend?" has context. Say "New Claude for Siri conversation" to clear it.
- **`NewClaudeConversationIntent`** clears that memory.
- The system prompt asks for short plain sentences with no markdown, because Siri reads
  the answer aloud.
- The API key is stored in your login Keychain. Model and effort are stored in UserDefaults.

## Build and install

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
xcodegen generate
```

```bash
xcodebuild -project ClaudeForSiri.xcodeproj -scheme ClaudeForSiri -configuration Release -derivedDataPath build build
```

```bash
cp -R "build/Build/Products/Release/Claude for Siri.app" /Applications/
```

```bash
open "/Applications/Claude for Siri.app"
```

Then, in the app window:

1. Paste your Anthropic API key (from console.anthropic.com → Settings → API keys) and click **Save key**.
2. Click **Ask Claude** under Test to check that the key works.
3. Try Siri: *"Ask Claude for Siri"*, *"Talk to Claude for Siri"*, or *"Hey Claude for Siri"*.

## Phrases

| Say | Does |
|---|---|
| Ask Claude for Siri | Siri asks for your question, then reads Claude's answer |
| Ask Claude for Siri a question | Same |
| Talk to Claude for Siri | Same |
| New Claude for Siri conversation | Forgets the previous exchange |

Siri phrases for App Shortcuts have to include the app's name. For a shorter trigger,
install the included **Ask Claude** shortcut, then say *"Hey Siri, Ask Claude"*:

```bash
plutil -convert binary1 -o "Ask Claude.wflow" Shortcut/AskClaude.plist && shortcuts sign --mode anyone --input "Ask Claude.wflow" --output "Ask Claude.shortcut" && open "Ask Claude.shortcut"
```

Click **Add Shortcut** when Shortcuts opens it.

## Settings

- **Model:** `claude-opus-5-5` by default. `claude-sonnet-5-5` and `claude-haiku-5-5` answer faster.
- **Effort:** `low` by default, because Siri gives an app limited time to respond.
  Raise it for harder questions if answers are coming back quickly enough.
- **Refusal fallback:** requests send `fallbacks: "default"` (beta
  `server-side-fallback-2026-07-01`). If a safety classifier declines a request, the API
  retries it on a fallback model instead of failing.

## Why it isn't listed under Siri → Extension (yet)

macOS 27 has a hidden "model delegation" hook, the same one the built-in ChatGPT
extension uses. `ClaudeForSiri/Sources/ModelDelegation.swift` implements it: it streams
Claude's answer into Siri, Writing Tools and Shortcuts.

The system only lists an app there if the app is signed with the restricted entitlement
`com.apple.developer.model-delegation`. Only Apple can issue a provisioning profile for
that entitlement, and Apple hasn't opened it to third parties. A locally signed build that
claims it is killed at launch. Until Apple opens it, the App Shortcut phrases above are
the way to reach Claude from Siri. If Apple does grant the entitlement, add it to the
target, sign with that profile, and the existing code should be picked up.

## Notes and limits

- The app is ad-hoc signed ("Sign to Run Locally"). If you move it to another Mac,
  Gatekeeper will warn you the first time you open it. Right-click it and choose Open.
- This is macOS only. The Swift sources use App Intents and compile for iOS too, but an
  iPhone build needs your Apple developer team for signing.
- Siri can't stream a reply, so long answers take a while. Keep questions conversational.
- Usage is billed to your Anthropic API account, separately from any Claude.ai subscription.

## Files

- `project.yml`: XcodeGen spec
- `Shortcut/AskClaude.plist`: source for the "Ask Claude" shortcut
- `ClaudeForSiri/Sources/AskClaudeIntent.swift`: the intents and the Siri phrases
- `ClaudeForSiri/Sources/ClaudeClient.swift`: Messages API client and conversation memory
- `ClaudeForSiri/Sources/ModelDelegation.swift`: experimental Siri extension hook (needs Apple's entitlement)
- `ClaudeForSiri/Sources/Storage.swift`: Keychain and settings
- `ClaudeForSiri/Sources/App.swift`: setup window
