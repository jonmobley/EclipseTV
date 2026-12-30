//
//  SlideDesignFile.swift
//  EclipseiPhone
//
//  Description: Keeps a slide's design inside its own picture file, as a
//               private PNG chunk right after the header. The file is still
//               an ordinary PNG everywhere, and Eclipse can open the design
//               again to edit the slide.
//  Thread Safety: Stateless - safe from any thread.
//

import Foundation
import zlib

// MARK: - SlideDesignFile

/// Reads and writes the design chunk of a slide's PNG.
///
/// A PNG is an 8-byte signature followed by chunks (length, type, data,
/// checksum). The first chunk is always the 25-byte header, so the design
/// chunk sits at a fixed place and finding it needs only a few bytes.
enum SlideDesignFile {

    // MARK: - Constants

    /// Chunk type: ancillary, private, safe to copy.
    static let chunkType = "ecSd"
    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    /// Signature (8) + header chunk (4 length + 4 type + 13 data + 4 checksum).
    private static let designOffset = 33
    private static let lengthBytes = 4
    private static let typeBytes = 4
    private static let checksumBytes = 4
    /// Largest design read from a file, in bytes.
    private static let maximumDesignBytes = 256 * 1024 * 1024

    // MARK: - Public Interface

    /// Adds a design to a PNG, replacing one that is already there.
    /// - Parameters:
    ///   - design: The design to keep.
    ///   - png: A PNG picture.
    /// - Returns: The PNG with the design inside, or nil when `png` is not a PNG.
    static func embed(_ design: SlideDesign, in png: Data) -> Data? {
        guard isPNG(png), let payload = try? JSONEncoder().encode(design) else { return nil }
        let bytes = [UInt8](png)
        let rest = existingChunkLength(in: bytes).map { designOffset + $0 } ?? designOffset
        var out = Data(bytes[0..<designOffset])
        let type = Array(chunkType.utf8)
        out.append(contentsOf: bigEndian(UInt32(payload.count)))
        out.append(contentsOf: type)
        out.append(payload)
        out.append(contentsOf: bigEndian(checksum(type: type, payload: payload)))
        out.append(contentsOf: bytes[rest...])
        return out
    }

    /// The design kept in a PNG.
    /// - Parameter png: A picture file's bytes.
    /// - Returns: The design, or nil when the picture has none we can read.
    static func design(in png: Data) -> SlideDesign? {
        let bytes = [UInt8](png)
        guard isPNG(png), let total = existingChunkLength(in: bytes) else { return nil }
        let start = designOffset + lengthBytes + typeBytes
        let end = designOffset + total - checksumBytes
        guard end <= bytes.count, start <= end else { return nil }
        guard end - start <= maximumDesignBytes,
              let design = try? JSONDecoder().decode(SlideDesign.self, from: Data(bytes[start..<end]))
        else { return nil }
        return design.checked()
    }

    /// A PNG without its design, so the file holds only what the picture shows.
    /// - Parameter png: A picture file's bytes.
    /// - Returns: The plain picture; `png` itself when it holds no design.
    static func removingDesign(from png: Data) -> Data {
        let bytes = [UInt8](png)
        guard isPNG(png), let total = existingChunkLength(in: bytes) else { return png }
        return Data(bytes[0..<designOffset]) + Data(bytes[(designOffset + total)...])
    }

    /// Takes the design out of a picture file that is leaving Eclipse.
    /// - Parameter url: A copy of a card's file, outside the app's own folder.
    static func removeDesign(at url: URL) {
        guard hasDesign(at: url), let data = try? Data(contentsOf: url) else { return }
        try? removingDesign(from: data).write(to: url, options: .atomic)
    }

    /// The design kept in a picture file.
    /// - Parameter url: A file on disk.
    static func design(at url: URL) -> SlideDesign? {
        guard hasDesign(at: url), let data = try? Data(contentsOf: url) else { return nil }
        return design(in: data)
    }

    /// Whether a picture file holds a design. Reads only the first few bytes.
    /// - Parameter url: A file on disk.
    static func hasDesign(at url: URL) -> Bool {
        guard url.isFileURL, url.pathExtension.lowercased() == "png",
              let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let wanted = designOffset + lengthBytes + typeBytes
        guard let head = try? handle.read(upToCount: wanted), head.count == wanted else { return false }
        return isPNG(head) && existingChunkLength(in: [UInt8](head), checkingBounds: false) != nil
    }

    // MARK: - Private Helpers

    private static func isPNG(_ data: Data) -> Bool {
        data.count >= designOffset && Array(data.prefix(signature.count)) == signature
    }

    /// Whole length (length + type + data + checksum) of the design chunk at
    /// the fixed place, or nil when another chunk is there.
    private static func existingChunkLength(in bytes: [UInt8], checkingBounds: Bool = true) -> Int? {
        let typeStart = designOffset + lengthBytes
        guard bytes.count >= typeStart + typeBytes,
              Array(bytes[typeStart..<typeStart + typeBytes]) == Array(chunkType.utf8) else { return nil }
        let length = bytes[designOffset..<typeStart].reduce(0) { $0 << 8 | Int($1) }
        let total = lengthBytes + typeBytes + length + checksumBytes
        if checkingBounds, designOffset + total > bytes.count { return nil }
        return total
    }

    private static func bigEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }

    private static func checksum(type: [UInt8], payload: Data) -> UInt32 {
        var crc = crc32(0, type, uInt(type.count))
        payload.withUnsafeBytes { buffer in
            if let base = buffer.bindMemory(to: UInt8.self).baseAddress {
                crc = crc32(crc, base, uInt(buffer.count))
            }
        }
        return UInt32(truncatingIfNeeded: crc)
    }
}
