//
//  VideoThumbnailPreviewViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import AVFoundation

protocol VideoThumbnailPreviewDelegate: AnyObject {
    func videoThumbnailPreview(_ controller: VideoThumbnailPreviewViewController, didFinishWithVideoURL videoURL: URL, selectedThumbnail: UIImage)
    func videoThumbnailPreviewDidCancel(_ controller: VideoThumbnailPreviewViewController)
}

class VideoThumbnailPreviewViewController: UIViewController {
    
    // MARK: - Properties
    
    weak var delegate: VideoThumbnailPreviewDelegate?
    private let videoURL: URL
    /// Caution from validation, shown alongside the format line.
    private let notice: String?
    private var asset: AVAsset
    private var imageGenerator: AVAssetImageGenerator
    private var videoDuration: CMTime = .zero
    private var currentTime: CMTime = .zero
    private var selectedThumbnail: UIImage?
    /// Bumps on every scrub request so stale generator callbacks never paint.
    private var scrubGeneration: UInt64 = 0
    /// A scrub frame is being made; the next request waits in `queuedScrub`.
    private var isGeneratingScrub = false
    private var queuedScrub: (time: CMTime, exact: Bool)?

    /// Square, like `VideoPosterFrame.maximumSize`, because `maximumSize` fits the frame
    /// inside the box: a 16:9 box gave a 9:16 clip a third of the width it gave a
    /// landscape one, and this frame is kept as the library thumbnail.
    private static let scrubPreviewSize = CGSize(width: 480, height: 480)
    private static let finalThumbnailSize = CGSize(width: 800, height: 800)

    // MARK: - UI Elements
    
    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        view.layer.cornerRadius = CornerRadii.standard
        view.clipsToBounds = true
        return view
    }()
    
    private let thumbnailImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.layer.cornerRadius = CornerRadii.compact
        imageView.clipsToBounds = true
        return imageView
    }()
    
    private let scrubberSlider: UISlider = {
        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = 0
        slider.minimumTrackTintColor = .accent
        slider.maximumTrackTintColor = .systemGray4
        slider.thumbTintColor = .white
        return slider
    }()
    
    private let timeLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = .scaledMonospacedDigit(14, weight: .medium, relativeTo: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.text = "00:00 / 00:00"
        return label
    }()
    
    /// Only a caution from import validation shows here. The "drag the slider" line
    /// and the pixel size / frame rate line were removed (owner's call, 2026-12-19).
    private let detailView = VideoImportDetailView()
    
    private let buttonStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 16
        return stack
    }()
    
    private let cancelButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Cancel", for: .normal)
        button.titleLabel?.font = .scaled(18, weight: .medium, maximumPointSize: 26)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.setTitleColor(.systemRed, for: .normal)
        button.backgroundColor = UIColor.systemRed.withAlphaComponent(0.1)
        button.layer.cornerRadius = 25
        return button
    }()
    
    private let useButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Use This Frame", for: .normal)
        button.titleLabel?.font = .scaled(18, weight: .medium, maximumPointSize: 26)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .accent
        button.layer.cornerRadius = 25
        return button
    }()
    
    // MARK: - Initialization
    
    init(videoURL: URL, notice: String? = nil) {
        self.videoURL = videoURL
        self.notice = notice
        self.asset = AVURLAsset(url: videoURL)
        self.imageGenerator = AVAssetImageGenerator(asset: asset)
        super.init(nibName: nil, bundle: nil)
        
        setupImageGenerator()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupActions()
        loadVideoInfo()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        generateThumbnail(at: .zero, exact: false)
    }

    deinit {
        imageGenerator.cancelAllCGImageGeneration()
    }

    // MARK: - Setup Methods

    private func setupImageGenerator() {
        imageGenerator.appliesPreferredTrackTransform = true
        configureGeneratorForScrubbing()
    }

    /// Small picture and a loose seek for live scrubbing. The tolerance used to be
    /// unlimited, which lands on the nearest keyframe: a short clip has one, at the
    /// start, so the picture never moved however far the slider was dragged.
    private func configureGeneratorForScrubbing() {
        let tolerance = CMTime(seconds: 0.2, preferredTimescale: 600)
        imageGenerator.maximumSize = Self.scrubPreviewSize
        imageGenerator.requestedTimeToleranceBefore = tolerance
        imageGenerator.requestedTimeToleranceAfter = tolerance
    }

    /// Tighter seek + full resolution for finger-up / confirm.
    private func configureGeneratorForExactFrame() {
        imageGenerator.maximumSize = Self.finalThumbnailSize
        imageGenerator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        imageGenerator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
    }
    
    private func setupUI() {
        view.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        
        // Add subviews
        view.addSubview(containerView)
        containerView.addSubview(thumbnailImageView)
        containerView.addSubview(detailView)
        containerView.addSubview(scrubberSlider)
        containerView.addSubview(timeLabel)
        containerView.addSubview(buttonStackView)
        
        buttonStackView.addArrangedSubview(cancelButton)
        buttonStackView.addArrangedSubview(useButton)
        
        // Setup constraints
        containerView.translatesAutoresizingMaskIntoConstraints = false
        thumbnailImageView.translatesAutoresizingMaskIntoConstraints = false
        detailView.translatesAutoresizingMaskIntoConstraints = false
        scrubberSlider.translatesAutoresizingMaskIntoConstraints = false
        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        buttonStackView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            // Container
            containerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            containerView.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.9),
            containerView.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.8),
            
            // Thumbnail image
            thumbnailImageView.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 20),
            thumbnailImageView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            thumbnailImageView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            thumbnailImageView.heightAnchor.constraint(equalTo: thumbnailImageView.widthAnchor, multiplier: 9.0/16.0),
            
            // Caution, when there is one
            detailView.topAnchor.constraint(equalTo: thumbnailImageView.bottomAnchor, constant: 8),
            detailView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            detailView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),

            // Scrubber slider
            scrubberSlider.topAnchor.constraint(equalTo: detailView.bottomAnchor, constant: 12),
            scrubberSlider.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            scrubberSlider.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            scrubberSlider.heightAnchor.constraint(equalToConstant: 44),
            
            // Time label
            timeLabel.topAnchor.constraint(equalTo: scrubberSlider.bottomAnchor, constant: 8),
            timeLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            timeLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            
            // Button stack
            buttonStackView.topAnchor.constraint(equalTo: timeLabel.bottomAnchor, constant: 24),
            buttonStackView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            buttonStackView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            buttonStackView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -20),
            buttonStackView.heightAnchor.constraint(equalToConstant: 50)
        ])
    }
    
    private func setupActions() {
        scrubberSlider.addTarget(self, action: #selector(scrubberValueChanged(_:)), for: .valueChanged)
        scrubberSlider.addTarget(
            self,
            action: #selector(scrubberTouchEnded(_:)),
            for: [.touchUpInside, .touchUpOutside, .touchCancel]
        )
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        useButton.addTarget(self, action: #selector(useButtonTapped), for: .touchUpInside)
    }
    
    private func loadVideoInfo() {
        detailView.configure(format: nil, notice: notice)

        Task {
            do {
                let duration = try await asset.load(.duration)
                await MainActor.run {
                    self.videoDuration = duration
                    self.updateTimeLabel()
                }
            } catch {
                await MainActor.run {
                    self.showError("Unable to load video information")
                }
            }
        }
    }
    
    // MARK: - Actions

    @objc private func scrubberValueChanged(_ sender: UISlider) {
        guard let time = timeForSliderValue(sender.value) else { return }
        currentTime = time
        updateTimeLabel()
        generateThumbnail(at: time, exact: false)
    }

    @objc private func scrubberTouchEnded(_ sender: UISlider) {
        guard let time = timeForSliderValue(sender.value) else { return }
        currentTime = time
        updateTimeLabel()
        // Snap to a nearer frame at full resolution once the finger lifts.
        generateThumbnail(at: time, exact: true)
    }

    @objc private func cancelButtonTapped() {
        imageGenerator.cancelAllCGImageGeneration()
        delegate?.videoThumbnailPreviewDidCancel(self)
    }

    @objc private func useButtonTapped() {
        // Always regenerate exact/high-res at the slider position before finishing.
        generateThumbnailForFinalUse()
    }

    private func generateThumbnailForFinalUse() {
        let targetTime = timeForSliderValue(scrubberSlider.value) ?? currentTime
        scrubGeneration &+= 1
        let id = scrubGeneration
        queuedScrub = nil
        imageGenerator.cancelAllCGImageGeneration()
        configureGeneratorForExactFrame()

        let fallbackTimes: [CMTime] = [
            targetTime,
            CMTime(seconds: max(videoDuration.seconds * 0.1, 0), preferredTimescale: 600),
            CMTime(seconds: 1.0, preferredTimescale: 600),
            .zero
        ]

        requestExactThumbnail(from: fallbackTimes, generation: id)
    }

    /// Tries each time until one succeeds, then finishes via the delegate.
    private func requestExactThumbnail(from times: [CMTime], generation: UInt64, index: Int = 0) {
        guard generation == scrubGeneration else { return }
        guard index < times.count else {
            let placeholder = UIImage(systemName: "video.fill")?
                .withTintColor(.white, renderingMode: .alwaysOriginal) ?? UIImage()
            selectedThumbnail = placeholder
            delegate?.videoThumbnailPreview(
                self, didFinishWithVideoURL: videoURL, selectedThumbnail: placeholder
            )
            return
        }

        let clamped = clampedTime(times[index])
        imageGenerator.generateCGImageAsynchronously(for: clamped) { [weak self] cgImage, _, error in
            guard let self else { return }
            DispatchQueue.main.async {
                guard generation == self.scrubGeneration else { return }
                if let cgImage, error == nil {
                    let thumbnail = UIImage(cgImage: cgImage)
                    self.thumbnailImageView.image = thumbnail
                    self.selectedThumbnail = thumbnail
                    self.delegate?.videoThumbnailPreview(
                        self, didFinishWithVideoURL: self.videoURL, selectedThumbnail: thumbnail
                    )
                    return
                }
                self.requestExactThumbnail(
                    from: times, generation: generation, index: index + 1
                )
            }
        }
    }

    // MARK: - Helper Methods

    /// Requests the frame at `time`. Scrub uses a loose seek; `exact` tightens it for
    /// finger-up.
    ///
    /// One request runs at a time and the newest waiting one goes next. Each slider
    /// movement used to cancel the request before it, so during a drag none ever
    /// finished and the picture stood still.
    private func generateThumbnail(at time: CMTime, exact: Bool) {
        if isGeneratingScrub {
            queuedScrub = (time, exact)
            return
        }
        isGeneratingScrub = true
        scrubGeneration &+= 1
        let id = scrubGeneration
        if exact {
            configureGeneratorForExactFrame()
        } else {
            configureGeneratorForScrubbing()
        }

        let clamped = clampedTime(time)
        imageGenerator.generateCGImageAsynchronously(for: clamped) { [weak self] cgImage, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isGeneratingScrub = false
                if id == self.scrubGeneration, let cgImage, error == nil {
                    let thumbnail = UIImage(cgImage: cgImage)
                    self.thumbnailImageView.image = thumbnail
                    self.selectedThumbnail = thumbnail
                }
                if let next = self.queuedScrub {
                    self.queuedScrub = nil
                    self.generateThumbnail(at: next.time, exact: next.exact)
                }
            }
        }
    }

    private func timeForSliderValue(_ value: Float) -> CMTime? {
        guard videoDuration.isValid, !videoDuration.isIndefinite else { return nil }
        return CMTime(
            seconds: Double(value) * videoDuration.seconds,
            preferredTimescale: videoDuration.timescale
        )
    }

    private func clampedTime(_ time: CMTime) -> CMTime {
        guard videoDuration.isValid, !videoDuration.isIndefinite else {
            return max(time, .zero)
        }
        return max(.zero, min(time, videoDuration))
    }
    
    private func updateTimeLabel() {
        let currentSeconds = currentTime.isValid ? currentTime.seconds : 0
        let totalSeconds = videoDuration.isValid ? videoDuration.seconds : 0
        
        let currentText = formatTime(currentSeconds)
        let totalText = formatTime(totalSeconds)
        
        timeLabel.text = "\(currentText) / \(totalText)"
    }
    
    private func formatTime(_ seconds: Double) -> String {
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
    
    private func showError(_ message: String) {
        // Prevent multiple alerts from being presented
        guard presentedViewController == nil else { return }
        
        let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
