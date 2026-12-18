# Contributing to NotchBuddy

Thanks for helping. NotchBuddy is a native macOS app written in Swift and SwiftUI.

## Build locally
- macOS 14 (Sonoma) or later.
- Xcode command line tools.
- Run `./build_app.sh` to build `NotchBuddy.app` in the repo folder.
- Run `INSTALL=1 ./build_app.sh` to also copy it to `/Applications`.

## Checks
- `./scripts/smoke_test.sh` runs the main verification modes.
- `--verify-refinements` covers chat commands, memory, proactive helpers, palette filters, and UI helpers.
- `--verify-gmail` runs the Gmail client against a local fake IMAP server and checks that sync never changes mail.
- `--verify-core`, `--verify-audio`, and `--verify-routing` cover other areas.

## Style
- Keep changes small and focused.
- Follow the existing Swift style and file layout in `Sources/NotchBuddy`.
- Do not add third-party packages unless there is a strong reason.
- Add a short check in `Verification.swift` for new logic when practical.

## Reporting issues
- Use the GitHub issue templates.
- For bugs, copy diagnostics from Customize → Help & What's New and paste them in the issue.
- Never share API keys, tokens, or private chat text.

## Sharing styles
- Use Customize → Appearance → Share on GitHub, or the Style share issue template.
