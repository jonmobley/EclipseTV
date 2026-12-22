import Testing
import UIKit
@testable import EclipseiPhone

/// Progress line and time left on the music card (2026-12-22).
@MainActor
struct AudioMiniPlayerProgressTests {

    @Test func unknownLengthShowsNothing() {
        #expect(AudioMiniPlayerProgress(current: 10, duration: 0) == nil)
        #expect(AudioMiniPlayerProgress(current: 10, duration: .nan) == nil)
        #expect(AudioMiniPlayerProgress(current: 10, duration: .infinity) == nil)
    }

    @Test func timeLeftRoundsUpToTheNextSecond() throws {
        let progress = try #require(AudioMiniPlayerProgress(current: 87.4, duration: 160))
        #expect(progress.secondsLeft == 73)
        #expect(progress.remainingText == "\u{2212}1:13")
        #expect(progress.spokenRemaining == "1:13 left")
        #expect(abs(progress.fraction - 87.4 / 160) < 0.0001)
    }

    @Test func lastSecondNeverReadsZero() throws {
        let progress = try #require(AudioMiniPlayerProgress(current: 159.6, duration: 160))
        #expect(progress.remainingText == "\u{2212}0:01")
    }

    @Test func clampsOutOfRangeTimes() throws {
        let before = try #require(AudioMiniPlayerProgress(current: -3, duration: 60))
        #expect(before.fraction == 0)
        #expect(before.remainingText == "\u{2212}1:00")
        let after = try #require(AudioMiniPlayerProgress(current: 75, duration: 60))
        #expect(after.fraction == 1)
        #expect(after.remainingText == "\u{2212}0:00")
    }

    @Test func hourLongTracksShowHours() throws {
        let progress = try #require(AudioMiniPlayerProgress(current: 0, duration: 3725))
        #expect(progress.remainingText == "\u{2212}1:02:05")
    }

    @Test func cardShowsTimeLeftAndFillsTheLine() {
        let bar = AudioMiniPlayerView(
            frame: CGRect(x: 0, y: 0, width: 361, height: AudioMiniPlayerView.preferredHeight)
        )
        bar.showTrack(title: "Chill Low Fi", details: "")
        #expect(bar.timeLeftText == nil)
        bar.applyProgress(current: 40, duration: 160)
        bar.layoutIfNeeded()
        #expect(bar.timeLeftText == "\u{2212}2:00")
        #expect(bar.progressFraction == 0.25)
        #expect(bar.spokenTrack == "Chill Low Fi, 2:00 left")
        bar.applyProgress(current: 0, duration: 0)
        #expect(bar.timeLeftText == nil)
        #expect(bar.spokenTrack == "Chill Low Fi")
    }
}
