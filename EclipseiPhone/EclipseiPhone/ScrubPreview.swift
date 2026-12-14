//
//  ScrubPreview.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import AVFoundation
import UIKit

// MARK: - Layout

/// Where the scrub preview sits: centred above the scrubber's knob, kept on screen.
enum ScrubPreviewLayout {

    /// Longest side of the picture.
    static let maxSide: CGFloat = 168
    /// Shortest side, so a very wide or very tall video still shows something.
    static let minSide: CGFloat = 72
    /// Gap between the bubble and the knob.
    static let gap: CGFloat = 10
    /// Closest the bubble gets to the container's edges.
    static let margin: CGFloat = 8

    /// Picture size for a video of `aspect` (width / height). 16:9 until known.
    static func pictureSize(aspect: CGFloat?) -> CGSize {
        let ratio = (aspect.map { $0.isFinite && $0 > 0 ? $0 : 16.0 / 9.0 }) ?? 16.0 / 9.0
        if ratio >= 1 {
            return CGSize(width: maxSide, height: max(minSide, (maxSide / ratio).rounded()))
        }
        return CGSize(width: max(minSide, (maxSide * ratio).rounded()), height: maxSide)
    }

    /// Frame for a bubble of `size` above `knob`, both in `container`'s coordinates.
    ///
    /// Follows the knob sideways but stops at the container's side margins. Sits
    /// above the knob; if there is no room above, it sits as high as it can.
    static func frame(size: CGSize, knob: CGRect, container: CGRect) -> CGRect {
        let minX = container.minX + margin
        let maxX = max(minX, container.maxX - margin - size.width)
        let x = min(max(knob.midX - size.width / 2, minX), maxX)
        let y = max(container.minY + margin, knob.minY - gap - size.height)
        return CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }
}

// MARK: - Bubble

/// The small picture (plus time) shown above the knob while scrubbing.
final class ScrubPreviewBubble: UIView {

    private let imageView = UIImageView()
    private let timeLabel = UILabel()
    private let timePlate = UIView()

    /// Width / height of the last frame shown, so the bubble takes the video's shape.
    private(set) var aspect: CGFloat?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = .black
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.borderWidth = 1
        layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(imageView)

        timePlate.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        timePlate.layer.cornerRadius = 6
        timePlate.layer.cornerCurve = .continuous
        addSubview(timePlate)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        timeLabel.textColor = .white
        timeLabel.textAlignment = .center
        timePlate.addSubview(timeLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var timeText: String? {
        get { timeLabel.text }
        set {
            timeLabel.text = newValue
            setNeedsLayout()
        }
    }

    var image: UIImage? { imageView.image }

    func show(_ image: UIImage) {
        imageView.image = image
        if image.size.height > 0 {
            aspect = image.size.width / image.size.height
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let text = timeLabel.sizeThatFits(bounds.size)
        let plate = CGSize(width: text.width + 12, height: text.height + 4)
        timePlate.frame = CGRect(
            x: ((bounds.width - plate.width) / 2).rounded(),
            y: bounds.height - plate.height - 6,
            width: plate.width,
            height: plate.height
        )
        timeLabel.frame = timePlate.bounds
    }
}

// MARK: - Frames

/// Pulls preview frames out of a video file while the scrubber is dragged.
///
/// Only the newest request counts: an older frame that arrives late is dropped,
/// so the picture never jumps backwards behind the finger.
final class ScrubPreviewFrameSource {

    let url: URL
    private let generator: AVAssetImageGenerator
    private var generation: UInt64 = 0

    init(url: URL) {
        self.url = url
        generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        let scale = UIScreen.main.scale
        let side = ScrubPreviewLayout.maxSide * scale
        generator.maximumSize = CGSize(width: side, height: side)
        // Nearest keyframe: fast enough to keep up with a finger.
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
    }

    /// Asks for the frame near `seconds`; `completion` runs on the main queue,
    /// and only if no newer request (or `cancel()`) came in meanwhile.
    func requestFrame(at seconds: Double, completion: @escaping (UIImage) -> Void) {
        generation &+= 1
        let id = generation
        generator.cancelAllCGImageGeneration()
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        generator.generateCGImageAsynchronously(for: time) { [weak self] cgImage, _, _ in
            guard let cgImage else { return }
            let image = UIImage(cgImage: cgImage)
            DispatchQueue.main.async {
                guard let self, id == self.generation else { return }
                completion(image)
            }
        }
    }

    func cancel() {
        generation &+= 1
        generator.cancelAllCGImageGeneration()
    }
}
