# my5470c

A small, native macOS app to keep a legacy **HP ScanJet 5470c** USB flatbed scanner useful on current
macOS (Apple Silicon and Intel) — instead of landfilling a working scanner or paying for commercial
software.

A scanner this old has no native macOS driver, so my5470c drives it through **[SANE](http://www.sane-project.org/)**
(the `avision` backend) by shelling out to `scanimage`, wrapped in a clean SwiftUI interface: pick the
scanner, choose resolution and mode, preview and crop, and save a PNG or TIFF.

> Status: early. See the milestones below.

## Requirements

- macOS 13+ (current). Legacy-macOS support is a later goal.
- [Homebrew](https://brew.sh) with SANE backends:
  ```sh
  brew install sane-backends
  ```
  The app detects whether `scanimage` is present and points you here if it isn't.
- The scanner connected over USB.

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
