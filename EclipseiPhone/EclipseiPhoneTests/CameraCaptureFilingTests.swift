//
//  CameraCaptureFilingTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import Testing
import UIKit
@testable import EclipseiPhone

/// A clip filed from the camera arrives with its card picture already made.
///
/// Leaves the Display Mode alone (it is set only through
/// `ExternalOutputOrientationFixture`, whose body may not `await`): the capture is
/// filed under whichever mode is current, which is the mode the store shows.
@MainActor
struct CameraCaptureFilingTests {

    @Test func filedClipHasItsPictureAsSoonAsItLands() async throws {
        // Upright phone recording: 640×360 sensor picture turned 90°, as the camera
        // writes it in a Vertical Show.
        let source = try await Self.writeUprightMovie(width: 640, height: 360)
        defer { try? FileManager.default.removeItem(at: source) }

        let record: CaptureRecord? = await withCheckedContinuation { continuation in
            CameraCaptureFiling.fileMovie(at: source, duration: 0, showId: nil) {
                continuation.resume(returning: $0)
            }
        }
        let filed = try #require(record)
        defer { CaptureStore.shared.purge(id: filed.id) }

        // No waiting on the grid's background loader: the picture is already there.
        let picture = try #require(TVLibraryStore.shared.thumbnail(for: filed.libraryFileName))
        #expect(picture.size.height > picture.size.width)
        #expect(filed.duration > 0.5)
    }

    // MARK: - Fixture

    /// A 1 s mid-grey H.264 movie stored sideways with a 90° display turn.
    private static func writeUprightMovie(width: Int, height: Int) async throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CaptureFiling-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        input.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(height), ty: 0)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for index in 0..<30 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixelBuffer = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            if let base = CVPixelBufferGetBaseAddress(pixelBuffer) {
                memset(base, 0x80, CVPixelBufferGetDataSize(pixelBuffer))
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            adaptor.append(
                pixelBuffer,
                withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 30)
            )
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? CameraFrameCompositor.ExportError.compositionFailed
        }
        return url
    }
}
