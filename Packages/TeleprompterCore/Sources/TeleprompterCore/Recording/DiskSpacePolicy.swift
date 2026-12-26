import Foundation

/// H9: how much free disk space recording needs.
public enum DiskSpacePolicy {
    public enum Level: Equatable, Sendable {
        case fine
        /// Warn, but allow recording.
        case low
        /// Do not start a new recording.
        case tooLowToStart
        /// Stop a running recording now, while there is still room to finish the file.
        case mustStop
    }

    public static let warnBelow: Int64 = 5_000_000_000
    public static let blockBelow: Int64 = 2_000_000_000
    public static let stopBelow: Int64 = 1_000_000_000

    public static func level(freeBytes: Int64) -> Level {
        switch freeBytes {
        case ..<stopBelow: .mustStop
        case ..<blockBelow: .tooLowToStart
        case ..<warnBelow: .low
        default: .fine
        }
    }
}
