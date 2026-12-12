# my5470c

A small, native macOS app to keep a legacy **HP ScanJet 5470c** USB flatbed scanner useful on current
macOS (Apple Silicon and Intel) — instead of landfilling a working scanner or paying for commercial
software.

A scanner this old has no native macOS driver, so my5470c drives it through **[SANE](http://www.sane-project.org/)**
by shelling out to `scanimage`, wrapped in a clean SwiftUI interface: pick the scanner, choose resolution
and (where the backend offers it) mode, preview and crop, and save a PNG or TIFF. Depending on your SANE
version the 5470c is handled by either the `avision` or the `hp5400` backend; the app reads each backend's
reported capabilities and adapts — the `hp5400` backend, for instance, scans in a fixed native colour mode
and exposes no mode setting.

> Status: early. See the milestones below.

## Requirements

- macOS 14+ (current). Legacy-macOS support is a later goal.
- [Homebrew](https://brew.sh) with SANE backends:
  ```sh
  brew install sane-backends
  ```
  The app detects whether `scanimage` is present and points you here if it isn't.
- A **Swift 6 toolchain** (Xcode 16 or newer). Check with `swift --version`.
- The scanner connected over USB — needed only to *scan*; the project builds and tests without it.

## Install and run

CLI-first: everything builds, runs and tests with the Swift toolchain — no Xcode project or run
configuration required.

```sh
# 1. Get the code
git clone https://github.com/adrian-rosario/my5470c.git
cd my5470c

# 2. Install the SANE backends (one time)
brew install sane-backends

# 3. Build and launch the app
swift build
swift run My5470cApp
```

Verify SANE can see the scanner (optional, needs the 5470c plugged in over USB):

```sh
scanimage -L        # should list the HP ScanJet 5470c via the avision backend
```

Run the unit tests — no scanner required, they run against captured CLI fixtures:

```sh
swift test
```

Check formatting the way CI does:

```sh
swift format lint --recursive --strict Sources Tests
```

Tests, build and the format lint are exactly what GitHub Actions runs on every push and pull request.

## How it works

```
SwiftUI app ──> ScanKit ──exec──> scanimage (SANE avision backend) ──USB──> HP ScanJet 5470c
```

`ScanKit` is a pure, testable Swift library: it builds the `scanimage` command line, runs it behind an
injectable process runner, and parses `scanimage -L` / `--help` into typed models. Only options the
scanner actually reports are shown (capability-driven). All of it is unit-tested against captured CLI
output, so it builds and tests without the scanner attached.

## Roadmap

- **M1** — ScanKit core: device discovery, capability parsing, scan command, errors (no hardware).
- **M2** — App shell: pick a scanner, choose settings, scan the full bed, save PNG/TIFF.
- **M3** — Preview + crop: low-res preview, select an area, scan just that region.
- **M4** — Robustness: SANE-availability guidance, device re-discovery, graceful failures.
- **Later** — bundle SANE (drop the Homebrew step), legacy-macOS build, signed/notarized release.

## Credits

Builds on the scanner CLI knowledge from the author's `pi-scan-print` project (same scanner, SANE
`avision` backend). SANE is by the SANE project; this app just talks to it.

## License

MIT — see [LICENSE](LICENSE).
