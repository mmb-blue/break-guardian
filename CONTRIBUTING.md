# Contributing to Break Guardian

Thanks for helping make Break Guardian calmer and more reliable!

## Local Setup

1. Ensure you have Xcode Command Line Tools (`swift --version` >= 5.9) and Node.js (`node --version` >= 18) installed on macOS 13+.
2. Clone the repository and run the full QA suite before and after your changes:
   ```bash
   ./tests/run_qa.sh
   ```

## Guidelines

- **Keep `ui/` portable:** Never add macOS-only APIs or native assumptions to `ui/` without guarding `isNative` (`window.webkit?.messageHandlers?.guardian`).
- **Keep Swift changes leak-free:** Always wrap `WKScriptMessageHandler` with `WeakScriptMessageHandler`, dispatch `WKWebView` callbacks on the main thread, and clean up timers/observers in `deinit`.
- **Add adversarial tests:** Any bug fix or state-machine change should include a regression test in `tests/ui_logic.test.mjs` and/or `tests/qa_ui_runner.swift`.
- **Never commit personal paths or tokens:** Keep `GuardianConfig.default` and `config.example.json` generic.
