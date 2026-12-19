//
//  VideoPosterFrameTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import Testing
import UIKit
@testable import EclipseiPhone

struct VideoPosterFrameTests {

    @Test func prefersZeroThenLaterTimesOnTypicalClips() {
        let times = VideoPosterFrame.candidateSeconds(duration: 10)
        #expect(times.first == 0)
        #expect(times.contains { abs($0 - 0.2) < 0.02 })
        #expect(times.contains { abs($0 - 0.5) < 0.02 })
        #expect(times.contains { abs($0 - 1) < 0.02 })
    }

    @Test func longVideosAlsoTryLaterTimes() {
        let movie = 88 * 60.0 + 23
        let times = VideoPosterFrame.candidateSeconds(duration: movie)
        #expect(times.first == 0)
        #expect(times.contains { abs($0 - 30) < 0.02 })
        #expect(times.contains { abs($0 - movie * 0.1) < 0.02 })
        #expect(times.allSatisfy { $0 >= 0 && $0 < movie })
    }

    @Test func typicalClipsKeepTheirLaterTimesInsideTheClip() {
        let times = VideoPosterFrame.candidateSeconds(duration: 8)
        #expect(times.contains { abs($0 - 3) < 0.02 })
        #expect(!times.contains { $0 > 4 })
    }

    @Test func shortClipsStayInsideDuration() {
        let times = VideoPosterFrame.candidateSeconds(duration: 0.2)
        #expect(!times.isEmpty)
        #expect(times.allSatisfy { $0 >= 0 && $0 <= 0.2 })
        #expect(!times.contains { $0 > 0.2 })
    }

    @Test func solidBlackIsNotAUsablePoster() {
        #expect(VideoPosterFrame.isUsable(swatch(.black)) == false)
    }

    @Test func aLitFrameIsAUsablePoster() {
        #expect(VideoPosterFrame.isUsable(swatch(.systemBlue)))
        #expect(VideoPosterFrame.isUsable(swatch(.white)))
    }

    @Test func missingFileReportsZeroDuration() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("missing-clip.mov")
        try? FileManager.default.removeItem(at: url)
        let seconds = await VideoPosterFrame.durationSeconds(at: url)
        #expect(seconds == 0)
    }

    /// A video that is dark all the way through (titles on black) still gets a
    /// poster: its tile used to stay on the film icon for good.
    @Test func aVideoThatIsDarkThroughoutStillGetsAPoster() async throws {
        let url = try await Self.writeClip(gray: 6)
        defer { try? FileManager.default.removeItem(at: url) }
        let poster = await VideoPosterFrame.poster(at: url)
        let image = try #require(poster)
        #expect(VideoPosterFrame.isUsable(image) == false)
    }

    @Test func aLitVideoGetsAUsablePoster() async throws {
        let url = try await Self.writeClip(gray: 160)
        defer { try? FileManager.default.removeItem(at: url) }
        let poster = await VideoPosterFrame.poster(at: url)
        #expect(VideoPosterFrame.isUsable(try #require(poster)))
    }

    @Test func aFileThatIsNotAVideoGetsNoPoster() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("not-a-video-\(UUID().uuidString).mov")
        try? Data("nope".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await VideoPosterFrame.poster(at: url) == nil)
    }

    /// Writes a one-second 320×180 clip of a single flat gray level (0–255).
    private static func writeClip(gray: UInt8) async throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("poster-clip-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 320,
            AVVideoHeightKey: 180
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 320,
                kCVPixelBufferHeightKey as String: 180
            ]
        )
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(
                nil, 320, 180, kCVPixelFormatType_32BGRA,
                [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer
            )
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            if let base = CVPixelBufferGetBaseAddress(pixels) {
                memset(base, Int32(gray), CVPixelBufferGetDataSize(pixels))
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            adaptor.append(pixels, withPresentationTime: CMTime(value: Int64(frame), timescale: 10))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }

    private func swatch(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 32, height: 32)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}
