//
//  MediaDownscaleTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

struct MediaDownscaleTests {

    @Test func shrunkPictureIsTheLimitInPixelsNotPoints() throws {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        let large = UIGraphicsImageRenderer(
            size: CGSize(width: 4032, height: 3024), format: format
        ).image { $0.fill(CGRect(x: 0, y: 0, width: 4032, height: 3024)) }

        let small = try #require(MediaValidator.downscaleImage(large).cgImage)

        #expect(small.width == 3840)
        #expect(small.height == 2880)
    }
}
