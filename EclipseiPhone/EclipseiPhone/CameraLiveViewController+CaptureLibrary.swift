//
//  CameraLiveViewController+CaptureLibrary.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Filing captures into the Eclipse library

extension CameraLiveViewController {

    /// Files a still in the Eclipse library, and in the Show the camera was opened from.
    ///
    /// This is in addition to the Photos save, not instead of it: without an in-app copy
    /// a capture can only reach a Show by being re-imported through the library picker.
    func fileStillInLibrary(_ image: UIImage) {
        CameraCaptureFiling.fileStill(image, showId: captureDestinationShowId)
    }

    /// Files a finished movie, copying from the Caches file kept for in-app review.
    func fileMovieInLibrary(at previewURL: URL, duration: TimeInterval) {
        CameraCaptureFiling.fileMovie(
            at: previewURL, duration: duration, showId: captureDestinationShowId
        )
    }
}

/// Files camera captures in the Eclipse library (and a Show), shared by the full-screen
/// camera and the grid's live camera hero.
@MainActor
enum CameraCaptureFiling {

    /// JPEG quality for the library copy of a still; Photos keeps the original.
    private static let stillJPEGQuality: CGFloat = 0.95

    static func fileStill(_ image: UIImage, showId: UUID?) {
        guard let data = image.jpegData(compressionQuality: stillJPEGQuality) else {
            return
        }
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString).jpg")
        do {
            try data.write(to: temp)
        } catch {
            return
        }
        register(
            at: temp, isVideo: false, duration: 0, showId: showId, picture: image,
            removingSource: true
        )
    }

    /// Files a finished movie. `completion` (tests) gets the record once it has landed.
    ///
    /// The card picture is made here, from the clip itself, and handed to the library
    /// with the new card. Left to the grid's own background loader, a fresh capture
    /// could show the plain film icon, and the hero had no still to show while the
    /// player opened the clip.
    static func fileMovie(
        at previewURL: URL,
        duration: TimeInterval,
        showId: UUID?,
        completion: ((CaptureRecord?) -> Void)? = nil
    ) {
        // The review file is the camera UI's, so it outlives this copy.
        Task { @MainActor in
            async let measured = VideoPosterFrame.durationSeconds(at: previewURL)
            async let poster = VideoPosterFrame.poster(at: previewURL)
            let seconds = await measured
            let resolved = seconds > 0.05 ? seconds : duration
            register(
                at: previewURL, isVideo: true, duration: resolved, showId: showId,
                picture: await poster, removingSource: false, completion: completion
            )
        }
    }

    private static func register(
        at url: URL,
        isVideo: Bool,
        duration: TimeInterval,
        showId: UUID?,
        picture: UIImage?,
        removingSource: Bool,
        completion: ((CaptureRecord?) -> Void)? = nil
    ) {
        CaptureStore.shared.addLocalCapture(
            fileURL: url,
            isVideo: isVideo,
            duration: duration,
            showId: showId
        ) { record in
            if removingSource {
                try? FileManager.default.removeItem(at: url)
            }
            if let record, let picture {
                TVLibraryStore.shared.setThumbnail(picture, forId: record.libraryFileName)
            }
            completion?(record)
        }
    }
}
