//
//  TemplateCatalogTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Testing
import UIKit
@testable import EclipseiPhone

/// The Templates catalog: what ships in the app, the art files behind it, and
/// the rules for reading a list and adding a frame.
struct TemplateCatalogTests {

    // MARK: - Built-in list

    @Test func fiveThemesShipInTheApp() throws {
        let catalog = TemplateCatalog.builtIn
        #expect(catalog.themes.map(\.name) == [
            "Everyday Gradient", "Everyday Minimal", "Everyday Paper", "Birthday", "Live"
        ])
        #expect(catalog.themes.map { $0.items(of: .frame).count } == [8, 8, 8, 6, 8])
        let gradient = try #require(catalog.themes.first)
        #expect(gradient.items(of: .background).count == 3)
        #expect(catalog.artKinds == [.frame, .background])
    }

    @Test func itemIdsAreUniqueAndNamesFitAFrameName() {
        let items = TemplateCatalog.builtIn.themes.flatMap(\.items)
        #expect(Set(items.map(\.id)).count == items.count)
        for item in items {
            #expect(!item.name.isEmpty)
            #expect(item.addedFrameName.count <= CameraFrame.maxNameLength)
        }
    }

    // MARK: - Art files

    @Test func everyPictureIsInTheAppAtTheExactSize() throws {
        for item in TemplateCatalog.builtIn.themes.flatMap(\.items) {
            for orientation in ExternalOutputOrientation.allCases {
                let image = try #require(
                    TemplateArtLibrary.image(for: item, orientation: orientation),
                    "missing \(item.fileName(for: orientation))"
                )
                let cg = try #require(image.cgImage)
                let expected = orientation == .landscape ? [1920, 1080] : [1080, 1920]
                #expect([cg.width, cg.height] == expected, "\(item.fileName(for: orientation))")
            }
        }
    }

    @Test func framesAreClearInTheMiddleAndBackgroundsAreSolid() throws {
        for item in TemplateCatalog.builtIn.themes.flatMap(\.items) {
            for orientation in ExternalOutputOrientation.allCases {
                let image = try #require(TemplateArtLibrary.image(for: item, orientation: orientation))
                let cg = try #require(image.cgImage)
                let centre = try #require(Self.alpha(of: cg, atX: 0.5, y: 0.45))
                let corner = try #require(Self.alpha(of: cg, atX: 0.5, y: 0.5))
                if item.kind == .frame {
                    #expect(centre == 0, "\(item.id) covers the middle")
                } else {
                    #expect(centre == 255 && corner == 255, "\(item.id) is see-through")
                }
            }
        }
    }

    @Test func coverPictureExists() throws {
        let cover = try #require(TemplateCatalog.builtIn.themes.first?.cover)
        #expect(TemplateArtLibrary.url(forFile: cover) != nil)
    }

    // MARK: - Reading a list

    @Test func aListFromANewerFormatIsIgnored() {
        let json = #"{"version": 99, "themes": []}"#
        #expect(TemplateCatalog(data: Data(json.utf8)) == nil)
        #expect(TemplateCatalog(data: Data("not json".utf8)) == nil)
    }

    @Test func unknownKindsAndEmptyThemesAreSkipped() throws {
        let json = #"""
        {"version": 1, "themes": [
          {"id": "a", "name": "A", "items": [
            {"id": "a.1", "kind": "frame", "name": "One", "landscape": "l.png", "vertical": "v.png"},
            {"id": "a.2", "kind": "hologram", "name": "Two", "landscape": "l.png", "vertical": "v.png"},
            {"id": "a.3", "kind": "textCard", "name": "Three", "landscape": "l.png", "vertical": "v.png"}
          ]},
          {"id": "b", "name": "B", "items": [
            {"id": "b.1", "kind": "hologram", "name": "One", "landscape": "l.png", "vertical": "v.png"}
          ]}
        ]}
        """#
        let catalog = try #require(TemplateCatalog(data: Data(json.utf8)))
        #expect(catalog.themes.map(\.id) == ["a"])
        #expect(catalog.themes[0].items.map(\.id) == ["a.1"])
        #expect(catalog.themes[0].items[0].hasWords == nil)
        #expect(catalog.artKinds == [.frame])
    }

    @Test func anItemNamesTheFileForEachShape() {
        let item = TemplateArtItem(
            id: "x", kind: .frame, name: "X", landscape: "wide.png", vertical: "tall.png", hasWords: false
        )
        #expect(item.fileName(for: .landscape) == "wide.png")
        #expect(item.fileName(for: .portrait) == "tall.png")
    }

    @Test func anAddedFrameIsNamedWithItsTheme() throws {
        let plain = TemplateArtItem(
            id: "x", kind: .frame, name: "Corners", landscape: "l.png", vertical: "v.png", hasWords: nil
        )
        #expect(plain.addedFrameName == "Corners")
        let birthday = try #require(TemplateCatalog.builtIn.themes.first { $0.id == "birthday" })
        let border = try #require(birthday.items.first { $0.id == "birthday.frame.full-border" })
        #expect(border.name == "Full Border")
        #expect(border.addedFrameName == "Birthday · Full Border")
    }

    @Test func kindWordsMatchTheMac() {
        #expect(TemplateKind.allCases.map(\.label) == ["Text Cards", "Camera Frames", "Backgrounds"])
    }

    // MARK: - Adding rules

    @Test func aFrameNeedsRoomInBothShapes() {
        #expect(TemplateAddRules.frameBlock(landscapeCount: 0, verticalCount: 0, limit: 60) == nil)
        #expect(TemplateAddRules.frameBlock(landscapeCount: 59, verticalCount: 59, limit: 60) == nil)
        #expect(TemplateAddRules.frameBlock(landscapeCount: 60, verticalCount: 0, limit: 60) == .full(.landscape))
        #expect(TemplateAddRules.frameBlock(landscapeCount: 0, verticalCount: 60, limit: 60) == .full(.portrait))
    }

    @Test func anItemCountsAsAddedOnlyWhileItsFramesExist() {
        let kept = UUID(), deleted = UUID()
        let saved = [kept.uuidString, deleted.uuidString, "not-an-id"]
        #expect(TemplateAddRules.liveFrameIds(saved) { $0 == kept } == [kept])
        #expect(TemplateAddRules.liveFrameIds(saved) { _ in false }.isEmpty)
    }

    @Test @MainActor func aThemeOfEightFramesFitsThreeTimes() {
        #expect(CameraFrameStore.maxFrameCount >= 24)
    }

    // MARK: - Helpers

    /// Alpha (0…255) of the pixel at a fraction of the picture's width and height.
    private static func alpha(of image: CGImage, atX x: CGFloat, y: CGFloat) -> UInt8? {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        context.draw(image, in: CGRect(x: -x * width, y: -(1 - y) * height, width: width, height: height))
        return pixel[3]
    }
}
