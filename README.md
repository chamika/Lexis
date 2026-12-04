# Lexis

A macOS menu-bar app that proofreads selected text from anywhere: native apps, Safari, Chrome and others.

1. Select text and right-click → **Lexis Proofread** (or app menu → Services → Lexis Proofread).
2. Lexis sends the text to an OpenAI-compatible or Anthropic-compatible API. This pass fixes spelling and grammar only, and a word-level diff shows what changed.
3. **Replace** pastes the result over your selection. **Copy** puts it on the clipboard.
4. **Rewrite** (with optional instructions) rewrites the whole text in two passes. Pass 1 rewrites to your instructions. Pass 2 runs the result through the [blader/humanizer](https://github.com/blader/humanizer) prompt (MIT, vendored in `Resources/humanizer`) to strip AI-writing tells.

## Build & install

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
scripts/build.sh        # Release build → ~/Applications/Lexis.app, registers the Service, launches it
```

First run:
- **Settings** (menu-bar icon → Settings…): provider, base URL, API key (stored in Keychain), and models. Each provider keeps its own URL, key and models, so you can switch back and forth.
  - **OpenAI-compatible** (`/chat/completions`): OpenAI, OpenRouter, Ollama (`http://localhost:11434/v1`), LM Studio and others.
  - **Anthropic-compatible** (Messages API, `/v1/messages`): the Anthropic API (`https://api.anthropic.com/v1`) and gateways that expose the same endpoint. Default model `claude-opus-5-5`; `claude-haiku-5-5` is a much cheaper choice for proofreading.
  - Local endpoints don't need a key.
- **Accessibility**: Replace sends ⌘V to the source app, which needs System Settings → Privacy & Security → Accessibility → Lexis. Without it, Replace falls back to copying.
- If the menu item doesn't appear, enable it in System Settings → Keyboard → Keyboard Shortcuts → Services → Text → Lexis Proofread.

`build.sh` signs with your first valid "Apple Development" identity (override with `LEXIS_SIGN_IDENTITY`), or ad-hoc if none. With a stable identity the Accessibility grant survives rebuilds. Ad-hoc builds need it re-granted each time.

## Development

```sh
xcodegen generate
xcodebuild -project Lexis.xcodeproj -scheme Lexis -derivedDataPath build test
```

Headless end-to-end check without an API key:

```sh
python3 scripts/mock_openai.py 8765 &                 # serves both APIs, logs each request as JSON
defaults write dev.chamika.Lexis baseURL http://127.0.0.1:8765/v1
# or, to exercise the Anthropic client:
# defaults write dev.chamika.Lexis provider anthropic
# defaults write dev.chamika.Lexis anthropic.baseURL http://127.0.0.1:8765/v1
open ~/Applications/Lexis.app
swift scripts/invoke_service.swift "I has teh cat."   # same entry point as the right-click menu
```

Opt-in debug hooks (`defaults write dev.chamika.Lexis LexisDebugSnapshots -bool YES`) let a script snapshot the panel to PNG and press Rewrite through distributed notifications. See `Sources/Support/DebugSnapshot.swift`.

To update the humanizer prompt: `scripts/fetch-humanizer.sh main` (it pins the new commit in `Resources/humanizer/COMMIT`).
