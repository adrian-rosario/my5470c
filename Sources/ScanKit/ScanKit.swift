import Foundation

/// my5470c's scanning engine. Pure and platform-light: everything here is driven by an injected
/// ``ProcessRunning`` (the only seam that touches the OS), so device discovery, capability parsing,
/// and scan-command building are all unit-tested against captured `scanimage` output — no scanner,
/// no Homebrew, no UI required in tests.
public enum ScanKit {
    public static let version = "0.0.1"
}
