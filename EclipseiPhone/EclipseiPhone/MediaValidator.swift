//
//  MediaValidator.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import AVFoundation

enum MediaValidationResult {
    case valid
    /// Importable, but with something the user should be told before committing.
    case warning(reason: String)
    case invalid(reason: String)
}

class MediaValidator {
    
    static func validateVideo(at url: URL) async -> MediaValidationResult {
        let asset = AVURLAsset(url: url)
        
        do {
            let duration = try await asset.load(.duration).seconds
            
            if duration > 120 * 60 {
                let minutes = Int(duration / 60)
                return .invalid(reason: "Video too long (\(minutes) minutes). Maximum allowed is 2 hours.")
            }

            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            guard let track = videoTracks.first else {
                return .invalid(reason: "Invalid video file or unsupported format")
            }

            let naturalSize = try await track.load(.naturalSize)
            let preferredTransform = try await track.load(.preferredTransform)
            
            let size = naturalSize.applying(preferredTransform)
            let width = abs(size.width)
            let height = abs(size.height)
            let maxDim = max(width, height)
            let minDim = min(width, height)

            if maxDim > 3840 {
                return .invalid(reason: "Video is too big (\(dimensionText(width, height))). The longest edge must be 3840 pixels or less.")
            }

            // Warn rather than reject: every output surface letterboxes video, so a
            // small clip still plays correctly — it just looks soft on a TV.
            var warning: String?
            if minDim < 720 {
                warning = "This video is low resolution (\(dimensionText(width, height))) and may look soft on a TV."
            }

            do {
                let fileAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
                if let fileSize = fileAttributes[.size] as? NSNumber,
                   fileSize.int64Value > 2_000_000_000 {
                    let fileSizeString = getFileSizeString(for: url) ?? "Unknown size"
                    return .invalid(reason: "File too large (\(fileSizeString)). Maximum allowed is 2GB.")
                }
            } catch {
                // If we can't get file size, proceed with validation
                // This prevents blocking valid videos due to file system errors
            }

            if let warning {
                return .warning(reason: warning)
            }
            return .valid
            
        } catch {
            return .invalid(reason: "Unable to analyze video file: \(error.localizedDescription)")
        }
    }

    /// Orientation-applied pixel dimensions, for messages that name a real size.
    private static func dimensionText(_ width: CGFloat, _ height: CGFloat) -> String {
        "\(Int(width.rounded())) × \(Int(height.rounded()))"
    }

    static func downscaleImage(_ image: UIImage, maxDimension: CGFloat = 3840) -> UIImage {
        let largestSide = max(image.size.width, image.size.height)
        guard largestSide > maxDimension else { return image }

        let scale = maxDimension / largestSide
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)

        // One pixel per point. The default is the screen's scale, which drew a
        // 3840 limit as 11520 pixels on a 3x phone and ran it out of memory.
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        let resizedImage = renderer.image { context in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        
        return resizedImage
    }

    // MARK: - Still Encoding

    /// Bytes to save a still as: PNG when it has see-through pixels, which JPEG
    /// would flatten onto white, otherwise JPEG at `jpegQuality`.
    static func stillData(
        for image: UIImage, jpegQuality: CGFloat
    ) -> (data: Data, fileExtension: String)? {
        if hasTransparency(image) {
            return image.pngData().map { ($0, "png") }
        }
        return image.jpegData(compressionQuality: jpegQuality).map { ($0, "jpg") }
    }

    /// Whether any pixel of `image` is less than fully opaque. An alpha channel
    /// alone is not enough: many opaque screenshots carry one.
    static func hasTransparency(_ image: UIImage) -> Bool {
        guard let cgImage = image.cgImage else { return false }
        switch cgImage.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        let width = cgImage.width, height = cgImage.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else { return false }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        let count = context.bytesPerRow * height
        return UnsafeBufferPointer(start: pixels, count: count).contains { $0 < 255 }
    }

    static func getFileSizeString(for url: URL) -> String? {
        do {
            let fileAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
            if let fileSize = fileAttributes[.size] as? NSNumber {
                let formatter = ByteCountFormatter()
                formatter.allowedUnits = [.useGB, .useMB]
                formatter.countStyle = .file
                return formatter.string(fromByteCount: fileSize.int64Value)
            }
        } catch {
            return nil
        }
        return nil
    }
}