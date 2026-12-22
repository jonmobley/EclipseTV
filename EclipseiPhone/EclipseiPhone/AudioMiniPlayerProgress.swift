import Foundation

/// How far the song on the music card has played, and the time left as shown
/// beside its name (2026-12-22). Nil while the song's length is unknown.
struct AudioMiniPlayerProgress: Equatable {
    /// `0…1`.
    let fraction: Double
    /// Whole seconds left, rounded up so the last second reads "−0:01", not "−0:00".
    let secondsLeft: Int

    init?(current: TimeInterval, duration: TimeInterval) {
        guard duration.isFinite, duration > 0 else { return nil }
        let played = current.isFinite ? min(max(current, 0), duration) : 0
        fraction = played / duration
        secondsLeft = Int((duration - played).rounded(.up))
    }

    /// "−1:12", or "−1:02:05" for an hour or more. Uses a real minus sign.
    var remainingText: String {
        "\u{2212}" + Self.clock(secondsLeft)
    }

    /// What VoiceOver reads: "1:12 left".
    var spokenRemaining: String {
        "\(Self.clock(secondsLeft)) left"
    }

    static func clock(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
