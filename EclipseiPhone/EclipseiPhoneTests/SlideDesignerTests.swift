//
//  SlideDesignerTests.swift
//  EclipseiPhoneTests
//
//  The slide designer on iPhone: a slide's picture carries its design, the
//  design opens again unchanged, and an edited slide keeps its place.
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation
import Testing
import UIKit
@testable import EclipseiPhone

@MainActor
struct SlideDesignerTests {

    // MARK: - Helpers

    private func makeStore() -> LocalAlbumStore {
        let suite = "SlideDesignerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return LocalAlbumStore(defaults: defaults)
    }

    private func sampleDesign(isVertical: Bool = false) -> SlideDesign {
        var design = SlideDesign(blend: TitleSlideBlend.all[2], isVertical: isVertical)
        design.elements = [.shape(.circle), .text("Team Awards")]
        return design
    }

    private func writeTemp(_ data: Data, name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(name)")
        try data.write(to: url)
        return url
    }

    // MARK: - The file

    @Test func aSlidesPictureOpensAsTheSameDesign() throws {
        let design = sampleDesign()
        let data = try #require(SlideDesignRenderer.pngData(for: design))
        let image = try #require(UIImage(data: data))
        #expect(image.size == CGSize(width: 1920, height: 1080))
        #expect(SlideDesignFile.design(in: data) == design)
    }

    @Test func aVerticalSlideIsDrawnTall() throws {
        let data = try #require(SlideDesignRenderer.pngData(for: sampleDesign(isVertical: true)))
        #expect(UIImage(data: data)?.size == CGSize(width: 1080, height: 1920))
    }

    @Test func aSlideWithNoBackgroundIsSeeThrough() throws {
        var design = sampleDesign()
        design.elements = []
        design.backgroundKind = .clear
        let image = try #require(SlideDesignRenderer.image(for: design)?.cgImage)
        #expect(image.alphaInfo != .none && image.alphaInfo != .noneSkipFirst && image.alphaInfo != .noneSkipLast)
    }

    @Test func onlyPNGFilesWithADesignCountAsSlides() throws {
        let data = try #require(SlideDesignRenderer.pngData(for: sampleDesign()))
        let slide = try writeTemp(data, name: "slide.png")
        let plain = try writeTemp(SlideDesignFile.removingDesign(from: data), name: "plain.png")
        let wrongName = try writeTemp(data, name: "slide.jpg")
        defer { [slide, plain, wrongName].forEach { try? FileManager.default.removeItem(at: $0) } }
        #expect(SlideDesignFile.hasDesign(at: slide))
        #expect(!SlideDesignFile.hasDesign(at: plain))
        #expect(!SlideDesignFile.hasDesign(at: wrongName))
    }

    @Test func anExportedSlideLeavesItsDesignBehind() throws {
        let data = try #require(SlideDesignRenderer.pngData(for: sampleDesign()))
        let slide = try writeTemp(data, name: "slide.png")
        let exported = SlideCards.exportCopy(of: slide)
        defer { [slide, exported].forEach { try? FileManager.default.removeItem(at: $0) } }
        #expect(exported != slide)
        #expect(!SlideDesignFile.hasDesign(at: exported))
        #expect(SlideDesignFile.hasDesign(at: slide))
        #expect(UIImage(contentsOfFile: exported.path)?.size == CGSize(width: 1920, height: 1080))
    }

    @Test func aPlainPictureIsExportedAsItIs() throws {
        let data = try #require(SlideDesignRenderer.pngData(for: sampleDesign()))
        let plain = try writeTemp(SlideDesignFile.removingDesign(from: data), name: "plain.png")
        defer { try? FileManager.default.removeItem(at: plain) }
        #expect(SlideCards.exportCopy(of: plain) == plain)
    }

    @Test func aDesignFromANewerEclipseIsNotOpened() {
        var design = sampleDesign()
        design.version = SlideDesign.currentVersion + 1
        #expect(design.checked() == nil)
    }

    // MARK: - The designer

    @Test func aBlankSlideStartsEmptyAndUndoTakesBackAnAdd() {
        let model = SlideDesignerModel(design: SlideDesign(blend: TitleSlideBlend.all[0]))
        #expect(model.design.elements.isEmpty)
        #expect(!model.canUndo)
        model.add(.text("Hello"))
        #expect(model.design.elements.count == 1)
        #expect(model.selectedID == model.design.elements[0].id)
        model.undo()
        #expect(model.design.elements.isEmpty)
    }

    @Test func aCircleStaysRoundWhenChanged() throws {
        let model = SlideDesignerModel(design: SlideDesign(blend: TitleSlideBlend.all[0]))
        model.add(.shape(.circle))
        let id = try #require(model.selectedID)
        model.update(id) { $0.width = 0.6; $0.height = 0.2 }
        let circle = try #require(model.selected)
        #expect(abs(circle.width * model.design.slideAspect - circle.height) < 0.0001)
    }

    @Test func aSlidesNameIsItsFirstWords() {
        #expect(sampleDesign().cardName == "Team Awards")
        #expect(SlideDesign(blend: TitleSlideBlend.all[0]).cardName == SlideDesign.fallbackName)
    }

    // MARK: - Templates

    private func templateFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SlideTemplates-\(UUID().uuidString)")
    }

    @Test func aSavedTemplateIsThereAfterTheAppRestarts() throws {
        let folder = templateFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let design = sampleDesign()
        let saved = try #require(SlideTemplateStore(folder: folder).save(design, named: "  Awards  "))
        #expect(saved.name == "Awards")
        let reopened = SlideTemplateStore(folder: folder)
        #expect(reopened.templates == [saved])
        #expect(reopened.templates.first?.design == design)
    }

    @Test func aTemplateWithNoNameTakesTheSlidesFirstWords() throws {
        let folder = templateFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(SlideTemplateStore(folder: folder).save(sampleDesign(), named: "   ")?.name == "Team Awards")
    }

    @Test func aDeletedTemplateStaysDeleted() throws {
        let folder = templateFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SlideTemplateStore(folder: folder)
        let first = try #require(store.save(sampleDesign(), named: "One"))
        let second = try #require(store.save(sampleDesign(isVertical: true), named: "Two"))
        store.delete(first.id)
        #expect(store.templates == [second])
        #expect(SlideTemplateStore(folder: folder).templates == [second])
    }

    @Test func aStoreWithNoFolderStartsEmpty() {
        #expect(SlideTemplateStore(folder: templateFolder()).templates.isEmpty)
    }

    // MARK: - The Show

    @Test func anEditedSlideKeepsItsPlaceAndCover() throws {
        let store = makeStore()
        let show = try store.create(name: "Awards", orientation: .landscape)
        ["a.jpg", "old.png", "c.jpg"].forEach { store.add(itemId: $0, toAlbumId: show.id) }
        store.setCover(itemId: "old.png", albumId: show.id)
        store.reorderSurface(store.album(id: show.id)?.resolvedSurfaceIds ?? [], albumId: show.id)

        #expect(store.replaceItem("old.png", with: "new.png", inAlbumId: show.id))

        let after = try #require(store.album(id: show.id))
        #expect(after.itemIds == ["a.jpg", "new.png", "c.jpg"])
        #expect(after.coverId == "new.png")
        #expect(after.surfaceIds?.contains("old.png") != true)
        if let surface = after.surfaceIds {
            let media = surface.filter { ["a.jpg", "new.png", "c.jpg"].contains($0) }
            #expect(media == ["a.jpg", "new.png", "c.jpg"])
        }
    }

    @Test func replacingASlideThatIsNotInTheShowChangesNothing() throws {
        let store = makeStore()
        let show = try store.create(name: "Awards", orientation: .landscape)
        store.add(itemId: "a.jpg", toAlbumId: show.id)
        #expect(!store.replaceItem("missing.png", with: "new.png", inAlbumId: show.id))
        #expect(store.album(id: show.id)?.itemIds == ["a.jpg"])
    }

    @Test func aCopiedSlideSitsRightAfterItsOriginal() throws {
        let store = makeStore()
        let show = try store.create(name: "Awards", orientation: .landscape)
        ["a.png", "b.jpg", "c.jpg"].forEach { store.add(itemId: $0, toAlbumId: show.id) }
        store.add(itemId: "copy.png", toAlbumId: show.id)
        store.move(itemId: "copy.png", after: "a.png", inAlbumId: show.id)
        #expect(store.album(id: show.id)?.itemIds == ["a.png", "copy.png", "b.jpg", "c.jpg"])
    }
}
