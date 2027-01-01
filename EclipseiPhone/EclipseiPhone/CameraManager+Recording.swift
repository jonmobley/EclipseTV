//
//  CameraManager+Recording.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

@preconcurrency import AVFoundation
import Photos
import UIKit

// MARK: - Photo / Video Capture

extension CameraManager: AVCaptureFileOutputRecordingDelegate {

    // MARK: - Photo

    /// Saves a full-resolution still of the current frame to Photos.
    ///
    /// Deliberately has no fallback to `latestSampleImage` or `lastFrame`. Both are
    /// downscaled to `tileStillMaxEdge`, and `lastFrame` outlives the session that
    /// produced it, so falling back would quietly write a stale thumbnail to the user's
    /// library instead of the frame they pressed the shutter on. Reporting `noFrame`
    /// ("No camera frame is ready yet.") is the honest answer.
    ///
    /// On success the completion also receives the still for in-app review (so the
    /// camera UI never has to bounce the user out to Photos).
    func capturePhotoToLibrary(
        completion: @escaping (Result<UIImage, Error>) -> Void
    ) {
        requestStill { [weak self] still in
            // Frame store is main-actor; hop explicitly (callback is main-queue in
            // practice, but not typed as @MainActor for the concurrency checker).
            Task { @MainActor in
                guard let self else { return }
                guard let still else {
                    completion(.failure(CaptureError.noFrame))
                    return
                }
                // The viewfinder aspect-fills the output shape (9:16 in Vertical), so
                // save the same trimmed picture rather than the whole 4:3 sensor frame.
                let viewfinderStill = MediaAspect.centerCropped(
                    still,
                    toAspect: MediaAspect.activeTarget
                )
                let output = CameraFrameCompositor.stillWithFrameIfNeeded(viewfinderStill)
                self.saveImageToPhotos(output) { result in
                    switch result {
                    case .success:
                        completion(.success(output))
                    case .failure(let error):
                        completion(.failure(error))
                    }
                }
            }
        }
    }

    // MARK: - Video

    /// Starts recording to a temp file (mic audio when authorized).
    func startRecording(completion: @escaping (Result<Void, Error>) -> Void) {
        Task { @MainActor in
            await self.ensureMicrophoneIfPossible()
            // Same horizon capture angle as stills / live preview (front may be 0°).
            let rotationAngle = self.horizonLevelCaptureRotationAngle()
            self.beginRecording(rotationAngle: rotationAngle, completion: completion)
        }
    }

    private func beginRecording(
        rotationAngle: CGFloat,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.prepareMovieOutputLocked(rotationAngle: rotationAngle)
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            guard !self.movieFileOutput.isRecording else {
                DispatchQueue.main.async { completion(.success(())) }
                return
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("EclipseCapture-\(UUID().uuidString).mov")
            self.movieFileOutput.startRecording(to: url, recordingDelegate: self)
            DispatchQueue.main.async {
                self.publishRecording(true)
                completion(.success(()))
            }
        }
    }

    /// Stops the active recording and saves it to Photos.
    ///
    /// Success may include a Caches copy of the movie for in-app review.
    func stopRecording(completion: ((Result<URL?, Error>) -> Void)? = nil) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.movieFileOutput.isRecording else {
            // The output can already be closed after an external teardown that
            // never ran the delegate. Re-publish so the record button, the flip
            // button, and the timer don't stay stuck in the recording state.
                self.isStoppingRecording = false
                DispatchQueue.main.async {
                    self.publishRecording(false)
                    completion?(.success(nil))
                }
                return
            }
            // Lock then background can both ask to stop — keep the newest completion.
            if let completion {
                self.stopRecordingCompletion = completion
            }
            guard !self.isStoppingRecording else { return }
            self.isStoppingRecording = true
            self.movieFileOutput.stopRecording()
        }
    }

    // MARK: - AVCaptureFileOutputRecordingDelegate

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        // File is closed — safe to tear down the session if background asked us to wait.
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.isStoppingRecording = false
            // The camera screen closed mid-recording: release the mic now the file is done.
            if !self.wantsRecordingAudio, !self.isCameraOnExternalScreen {
                self.removeMicrophoneLocked()
            }
            guard self.stopSessionWhenRecordingFinishes else { return }
            self.stopSessionWhenRecordingFinishes = false
            self.stopCaptureSessionLocked()
            // The movie can finish after the app is back in front (or after the
            // camera was reopened) — the deferred stop must not leave it black.
            DispatchQueue.main.async {
                guard self.wantsSessionRunning else { return }
                self.startCaptureIfPossible(attempt: 0, completion: {})
            }
        }

        if let error {
            DispatchQueue.main.async { [weak self] in
                self?.publishRecording(false)
                let completion = self?.stopRecordingCompletion
                self?.stopRecordingCompletion = nil
                completion?(.failure(error))
            }
            try? FileManager.default.removeItem(at: outputFileURL)
            return
        }

        Task { [weak self] in
            await self?.finishRecording(rawFileURL: outputFileURL)
        }
    }

    /// Trims to the viewfinder shape (and burns the frame in), then saves Photos + Caches preview.
    private func finishRecording(rawFileURL: URL) async {
        // File is closed — clear the recording chrome before a possibly slow burn-in.
        await MainActor.run { self.publishRecording(false) }

        let framedURL = await CameraFrameCompositor.viewfinderVideoURLIfNeeded(
            from: rawFileURL
        )
        let urlToSave = framedURL ?? rawFileURL
        // Keep a Caches copy for the in-app viewer before Photos ingest deletes the temp.
        let previewURL = Self.persistCapturePreview(from: urlToSave)
        // So lock/background stops (no UI completion) still feed the last-capture button.
        rememberInAppVideoPreview(previewURL)

        let saveResult = await saveVideoToPhotosAsync(urlToSave)
        await MainActor.run {
            let completion = self.stopRecordingCompletion
            self.stopRecordingCompletion = nil
            switch saveResult {
            case .success:
                completion?(.success(previewURL))
            case .failure(let error):
                if let previewURL {
                    // Drop the remembered URL with the file — otherwise Last Capture
                    // enables and opens a movie that is no longer on disk.
                    self.rememberInAppVideoPreview(nil)
                    try? FileManager.default.removeItem(at: previewURL)
                }
                completion?(.failure(error))
            }
        }
        try? FileManager.default.removeItem(at: rawFileURL)
        if let framedURL {
            try? FileManager.default.removeItem(at: framedURL)
        }
    }

    /// Async wrapper so Photos' Sendable completion never captures `CameraManager`.
    private func saveVideoToPhotosAsync(_ fileURL: URL) async -> Result<Void, Error> {
        await withCheckedContinuation { continuation in
            saveVideoToPhotos(fileURL) { result in
                continuation.resume(returning: result)
            }
        }
    }

    /// Copies `source` into Caches for in-app playback; nil if the copy fails.
    private static func persistCapturePreview(from source: URL) -> URL? {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CameraCaptures", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent("\(UUID().uuidString).mov")
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: source, to: dest)
            return dest
        } catch {
            return nil
        }
    }

    // MARK: - Private

    private func ensureMicrophoneIfPossible() async {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            break
        case .notDetermined:
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        default:
            break
        }
    }

    private func prepareMovieOutputLocked(rotationAngle: CGFloat) throws {
        let session = captureSession
        // Reconfiguring a running session blinks the camera on the TV, so only when
        // something is missing. Connection settings below need no configuration block.
        let needsConfiguration = needsRecordingReconfigurationLocked(session)
        if needsConfiguration { session.beginConfiguration() }
        defer { if needsConfiguration { session.commitConfiguration() } }

        if !session.outputs.contains(movieFileOutput) {
            guard session.canAddOutput(movieFileOutput) else {
                throw CaptureError.cannotAddMovieOutput
            }
            session.addOutput(movieFileOutput)
        }

        // The movie connection defaults to the sensor's native orientation, which lands
        // sideways in Photos whenever the preview is rotated.
        if let videoConnection = movieFileOutput.connection(with: .video) {
            if videoConnection.isVideoRotationAngleSupported(rotationAngle) {
                videoConnection.videoRotationAngle = rotationAngle
            }
            // Front camera: match the mirrored preview (same as the frame tap).
            // Read the active device, not `cameraPosition` — that publishes to the main
            // queue, so a recording started right after a flip would see the old lens
            // and save an unmirrored selfie.
            if videoConnection.isVideoMirroringSupported {
                videoConnection.automaticallyAdjustsVideoMirroring = false
                videoConnection.isVideoMirrored = self.videoDevice?.position == .front
            }
        }

        if needsConfiguration { attachMicrophoneInConfigurationLocked(session) }
    }

    /// Whether the movie output or the mic is still to be added.
    private func needsRecordingReconfigurationLocked(_ session: AVCaptureSession) -> Bool {
        Self.needsRecordingReconfiguration(
            hasMovieOutput: session.outputs.contains(movieFileOutput),
            hasMicrophone: audioDeviceInput != nil,
            microphoneAllowed: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        )
    }

    static func needsRecordingReconfiguration(
        hasMovieOutput: Bool,
        hasMicrophone: Bool,
        microphoneAllowed: Bool
    ) -> Bool {
        !hasMovieOutput || (microphoneAllowed && !hasMicrophone)
    }

    // MARK: - Recording audio (no blips in other apps' music)

    /// Called when a screen that can record appears (`owner` names it): turns the mic on now, so pressing record
    /// or stop changes nothing about audio. Not with an AirPlay / HDMI screen attached: there
    /// switching the audio held up the picture and blacked out the TV, so the mic waits for Record. Switching the mic on or off makes iOS re-route
    /// audio, which cuts other apps' music (Spotify…) for a moment; doing it at record
    /// start and stop put that cut on every recording.
    @MainActor
    func armRecordingAudio(owner: String) {
        let hasExternalScreen = ExternalDisplayManager.shared.isConnected
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.recordingAudioOwners.insert(owner)
            // Called on every hero refresh, also by a new owner (a photo refreshes the
            // Show's hero): touch the session only when there is something to add.
            let session = self.captureSession
            let needsMovieOutput = !session.outputs.contains(self.movieFileOutput)
            let needsMicrophone = !hasExternalScreen
                && self.needsRecordingReconfigurationLocked(session)
            guard needsMovieOutput || needsMicrophone else { return }
            session.beginConfiguration()
            if !session.outputs.contains(self.movieFileOutput),
               session.canAddOutput(self.movieFileOutput) {
                session.addOutput(self.movieFileOutput)
            }
            if !hasExternalScreen {
                self.attachMicrophoneInConfigurationLocked(session)
            }
            session.commitConfiguration()
        }
    }

    /// Called when that screen goes away; the mic stays while another owner is up. A
    /// recording still being written keeps
    /// the mic until its file is closed (`fileOutput(_:didFinishRecordingTo:...)`).
    func disarmRecordingAudio(owner: String) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.recordingAudioOwners.remove(owner) != nil,
                  !self.wantsRecordingAudio else { return }
            self.removeUnusedMicrophoneLocked()
        }
    }

    /// Taking the mic off blinks the camera feed, so it stays on while the camera is
    /// on a TV and comes off once it has left.
    func setCameraOnExternalScreen(_ onScreen: Bool) {
        sessionQueue.async { [weak self] in
            guard let self, self.isCameraOnExternalScreen != onScreen else { return }
            self.isCameraOnExternalScreen = onScreen
            guard !onScreen else { return }
            // Behind the switch to whatever replaces the camera.
            self.sessionQueue.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.removeUnusedMicrophoneLocked()
            }
        }
    }

    private func removeUnusedMicrophoneLocked() {
        guard audioDeviceInput != nil, !wantsRecordingAudio, !isCameraOnExternalScreen,
              !movieFileOutput.isRecording, !isStoppingRecording else { return }
        removeMicrophoneLocked()
    }

    /// Adds the mic (when permitted) inside an open `beginConfiguration` block.
    private func attachMicrophoneInConfigurationLocked(_ session: AVCaptureSession) {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              audioDeviceInput == nil,
              let mic = AVCaptureDevice.default(for: .audio) else { return }
        // Record with the mic without stopping music from other apps.
        AppAudioSession.beginRecording()
        do {
            let input = try AVCaptureDeviceInput(device: mic)
            if session.canAddInput(input) {
                session.addInput(input)
                audioDeviceInput = input
            }
        } catch {
            logger.error("Mic input failed: \(error.localizedDescription)")
        }
    }

    /// The mic is only needed while the full-screen camera is open; keeping it in the
    /// session would hold the recording audio session (and the orange mic dot) for the
    /// home Camera tile too.
    private func removeMicrophoneLocked() {
        if let input = audioDeviceInput {
            let session = captureSession
            session.beginConfiguration()
            session.removeInput(input)
            session.commitConfiguration()
            audioDeviceInput = nil
        }
        AppAudioSession.endRecording()
    }

    private func saveImageToPhotos(
        _ image: UIImage,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        requestPhotoAddAccess { granted in
            guard granted else {
                completion(.failure(CaptureError.photosDenied))
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }, completionHandler: { ok, error in
                DispatchQueue.main.async {
                    if ok {
                        completion(.success(()))
                    } else {
                        completion(.failure(error ?? CaptureError.saveFailed))
                    }
                }
            })
        }
    }

    private func saveVideoToPhotos(
        _ fileURL: URL,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        requestPhotoAddAccess { granted in
            guard granted else {
                completion(.failure(CaptureError.photosDenied))
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: fileURL)
            }, completionHandler: { ok, error in
                if ok {
                    completion(.success(()))
                } else {
                    completion(.failure(error ?? CaptureError.saveFailed))
                }
            })
        }
    }

    private func requestPhotoAddAccess(completion: @escaping (Bool) -> Void) {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch status {
        case .authorized, .limited:
            completion(true)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
                completion(newStatus == .authorized || newStatus == .limited)
            }
        default:
            completion(false)
        }
    }

    /// Capture failures surfaced to the camera UI.
    enum CaptureError: LocalizedError {
        case noFrame
        case cannotAddMovieOutput
        case photosDenied
        case saveFailed

        var errorDescription: String? {
            switch self {
            case .noFrame:
                return "No camera frame is ready yet."
            case .cannotAddMovieOutput:
                return "Could not start video recording."
            case .photosDenied:
                return "Allow Photos access to save captures."
            case .saveFailed:
                return "Could not save to Photos."
            }
        }
    }
}
