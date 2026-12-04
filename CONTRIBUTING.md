# Contributing

Thanks for your interest in my5470c.

## Conventions

- **CLI-first.** Everything builds, runs and tests with the Swift toolchain — no
  Xcode project or run configs required. Use a recent Swift 6 toolchain
  (Xcode 16+).
  ```sh
  swift test   # unit tests (ScanKit) — no scanner needed
  swift build
  swift run My5470cApp
  ```
- **Small, single-purpose files** with clear names.
- **Tests on all real logic.** `ScanKit` is pure and testable: the command
  builder, capability parsing and error handling are unit-tested against
  captured `scanimage` CLI output, so they run without the scanner attached.
  Tests use **Swift Testing** (`@Test` / `#expect`).
- **Formatting** is enforced with **swift-format**
  (`swift format lint --strict Sources Tests`).
- **Conventional commits** (`feat:`, `fix:`, `test:`, `docs:`, `refactor:`).
- CI must be green — GitHub Actions runs build, test and the format lint on every
  push and pull request.

## Architecture

Keep `ScanKit` free of SwiftUI and hardware I/O so it stays unit-testable: it
builds the `scanimage` command line and parses its output behind an injectable
process runner. The SwiftUI app layer is the only place that touches the real
process and the screen.

## Scope

A small, focused utility to keep one legacy scanner useful on current macOS — not
a general-purpose scanning suite.
