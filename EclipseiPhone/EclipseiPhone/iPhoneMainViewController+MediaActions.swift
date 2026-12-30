//
//  iPhoneMainViewController+MediaActions.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

// iPhoneMainViewController+MediaActions.swift
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import os

// MARK: - Media Picking & Transfer Actions

extension iPhoneMainViewController {

    /// Begins re-sending a purged Apple TV item: flags the next transfer as a restore
    /// (so the TV puts it back in its original slot) and opens the existing picker.
    /// Restoring into a specific slot is a TV-side operation, so it still requires a live
    /// connection.
    func beginResend(forItemId id: String) {
        guard let selectedPeer = selectedPeer, connectionManager.isConnectedToPeer(selectedPeer) else {
            showPresentationToast("Connect Apple TV in Settings first")
            return
        }
        connectionManager.pendingRestoreId = id
        presentResendMediaPicker()
    }

    /// Opens the video frame picker to replace an existing item’s poster thumbnail.
    func beginChangeVideoThumbnail(forItemId id: String) {
        guard let item = TVLibraryStore.shared.items.first(where: { $0.id == id }),
              item.isVideo,
              let url = LocalMediaStore.shared.localURL(forId: id) else {
            showPresentationToast("Couldn't open that video.")
            return
        }
        pendingThumbnailEditItemId = id
        showVideoThumbnailPreview(for: url)
    }

    /// Writes a new poster for an existing video (phone tile + optional EclipseTV push).
    func applyVideoThumbnail(_ thumbnail: UIImage, forItemId id: String, videoURL: URL) {
        TVLibraryStore.shared.setThumbnail(thumbnail, forId: id, isChosen: true)
        saveCustomThumbnail(thumbnail, for: videoURL)
        _ = connectionManager.sendCustomVideoThumbnail(thumbnail, videoFileName: videoURL.lastPathComponent)
        Haptics.impactLight()
    }

    /// Opens the aspect cropper so the user can re-frame an existing library item.
    ///
    /// Stills arrive from Screen Fit → Custom (the original file is left alone), so
    /// they frame to the output picture, custom screen size included. Videos still
    /// permanently crop via `VideoCropExporter`, so they keep the library shape: the
    /// file outlives the display setting and is what Apple TV plays.
    func beginEditCrop(forItemId id: String) {
        guard let item = TVLibraryStore.shared.items.first(where: { $0.id == id }) else { return }
        let target = MediaAspect.activeTarget
        let modeName = ExternalOutputSettings.isVerticalMode ? "Vertical" : "Landscape"
        let instruction = "Drag and pinch to reframe your \(modeName) crop"

        if item.isVideo {
            beginVideoEditCrop(
                itemId: id,
                target: MediaAspect.libraryTarget,
                instruction: instruction
            )
            return
        }

        beginStillFramingEdit(
            item: item,
            target: target,
            instruction: instruction
        )
    }

    /// Destructive video re-crop via the existing exporter path.
    private func beginVideoEditCrop(
        itemId id: String,
        target: CGFloat,
        instruction: String
    ) {
        guard let url = LocalMediaStore.shared.localURL(forId: id) else {
            showPresentationToast("Couldn't edit that video.")
            return
        }
        showPresentationToast("Preparing crop…", duration: 30)
        Task { @MainActor in
            guard let frame = await VideoCropExporter.previewFrame(at: url) else {
                self.showPresentationToast("Couldn't edit that video.")
                return
            }
            self.removePresentationToastIfPresent()
            self.pendingEditItemId = id
            self.pendingVideoCropURL = url
            self.pendingVideoThumbnail = TVLibraryStore.shared.thumbnail(for: id) ?? frame
            self.pendingVideoCropPreviewSize = MediaAspect.normalized(frame).size
            let cropper = AspectCropViewController(
                image: frame,
                targetAspect: target,
                instruction: instruction,
                confirmTitle: "Save"
            )
            cropper.delegate = self
            cropper.modalPresentationStyle = .overFullScreen
            self.present(cropper, animated: true)
        }
    }

    /// Non-destructive still framing: Save stores a normalized rect. Reset lives inside
    /// the editor and only returns the view to Fit; Fit / Fill in the menu drop a framing.
    ///
    /// Without a saved framing the editor opens showing what the tile shows now — Fit
    /// or Fill — so the first drag or pinch starts from the current look.
    private func beginStillFramingEdit(
        item: LibraryItemDTO,
        target: CGFloat,
        instruction: String
    ) {
        let image: UIImage?
        if let url = LocalMediaStore.shared.localURL(forId: item.id) {
            image = UIImage(contentsOfFile: url.path)
        } else {
            image = TVLibraryStore.shared.thumbnail(for: item.id)
        }
        guard let image else {
            showPresentationToast("Couldn't edit that image.")
            return
        }

        let normalized = MediaAspect.normalized(image)
        let cropper = AspectCropViewController(
            image: normalized,
            targetAspect: target,
            instruction: instruction,
            confirmTitle: "Save"
        )
        let stored = MediaFramingStore.framing(forId: item.id)
        if let stored {
            cropper.initialCropRect = stored.rect(in: normalized.size)
        } else if !MediaFitSettings.isFill(forId: item.id) {
            cropper.initialCropRect = MediaCropGeometry.fitRect(
                in: normalized.size, aspect: target
            )
        }
        ReframeLog.emit("""
        [Reframe] OPEN id=\(item.id) target=\(ReframeLog.fmt(target))
          file \(ReframeLog.image(image)) normalized \(ReframeLog.image(normalized))
          thumb \(ReframeLog.image(TVLibraryStore.shared.thumbnail(for: item.id)))
          stored \(ReframeLog.framing(stored)) \
        initial \(cropper.initialCropRect.map(ReframeLog.rect) ?? "fill")
        """)
        cropper.onFramingChosen = { [weak self, weak cropper] rect in
            guard let self, let cropper else { return }
            let framing = MediaFraming(rect: rect, in: cropper.sourceImage.size)
            self.libraryViewController.applyFraming(framing, to: item)
            cropper.dismiss(animated: true)
        }
        cropper.delegate = self
        cropper.modalPresentationStyle = .overFullScreen
        present(cropper, animated: true)
    }

    /// Writes a re-cropped still over the existing library item and re-sends if linked.
    ///
    /// Kept for the import / video-adjacent destructive path; still Edit uses framing.
    func replaceEditedImage(_ image: UIImage, itemId: String) {
        let optimized = MediaValidator.downscaleImage(image)
        // The id keeps its old extension; readers go by the file's contents.
        guard let data = MediaValidator.stillData(for: optimized, jpegQuality: 0.85)?.data else {
            showPresentationToast("Couldn't save the cropped image.")
            return
        }

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(itemId)
        do {
            try data.write(to: tempURL, options: .atomic)
        } catch {
            showPresentationToast("Couldn't save the cropped image.")
            return
        }

        LocalMediaStore.shared.store(fileURL: tempURL, forId: itemId)
        TVLibraryStore.shared.setThumbnail(optimized, forId: itemId)
        refreshAirPlayIfLive(itemId: itemId)

        guard isConnected() else {
            cleanupTempFile(at: tempURL)
            return
        }

        connectionManager.pendingRestoreId = itemId
        currentTempFileURL = tempURL
        showTransferUI()
        if !connectionManager.sendImage(at: tempURL) {
            hideTransferUI()
            showPresentationToast("Failed to update image on Apple TV.")
            cleanupTempFile(at: tempURL)
            currentTempFileURL = nil
            connectionManager.pendingRestoreId = nil
        }
    }

    /// Writes a re-cropped video over the existing library item and re-sends if linked.
    func replaceEditedVideo(at croppedURL: URL, itemId: String, thumbnail: UIImage) {
        let namedURL = FileManager.default.temporaryDirectory.appendingPathComponent(itemId)
        try? FileManager.default.removeItem(at: namedURL)
        do {
            try FileManager.default.copyItem(at: croppedURL, to: namedURL)
        } catch {
            showPresentationToast("Couldn't save the edited video.")
            cleanupTempFile(at: croppedURL)
            return
        }
        cleanupTempFile(at: croppedURL)

        LocalMediaStore.shared.store(fileURL: namedURL, forId: itemId)
        TVLibraryStore.shared.setThumbnail(thumbnail, forId: itemId)
        saveCustomThumbnail(thumbnail, for: namedURL)
        refreshAirPlayIfLive(itemId: itemId)

        guard isConnected() else {
            cleanupTempFile(at: namedURL)
            return
        }

        connectionManager.pendingRestoreId = itemId
        currentTempFileURL = namedURL
        sendMediaToAppleTV(namedURL)
    }

    /// If `itemId` is currently live, refreshes the AirPlay surface with the new file.
    private func refreshAirPlayIfLive(itemId: String) {
        guard TVLibraryStore.shared.currentId == itemId,
              let item = TVLibraryStore.shared.items.first(where: { $0.id == itemId }) else {
            return
        }
        ExternalDisplayManager.shared.present(
            .forLibraryItem(item, thumbnail: TVLibraryStore.shared.thumbnail(for: itemId))
        )
    }

    /// The Library page's "+": photos, videos and PDFs go into the Library only,
    /// even while a Show is open on the Show tab. No Website / Web Video here: the
    /// Library page does not list websites (nor does the Mac's), so they are added
    /// from a Show's "+".
    func makeLibraryAddMenu() -> UIMenu {
        let media = UIAction(
            title: "Photos & Videos",
            image: UIImage(systemName: "photo.on.rectangle")
        ) { [weak self] _ in
            guard let self else { return }
            self.pendingAlbumId = nil
            self.pendingSlideshowShowId = nil
            self.showImportPicker()
        }
        let pdf = UIAction(
            title: "PDF",
            image: UIImage(systemName: ThumbnailTypeIcon.pdf.systemName)
        ) { [weak self] _ in
            guard let self else { return }
            self.pendingAlbumId = nil
            self.pendingPDFLibraryOnly = true
            self.showPDFPicker()
        }
        return UIMenu(title: "Add to Library", children: [media, pdf])
    }

    /// The Show "+" (header and the grid's "+" card): a drawer of every choice.
    /// Built each time it opens, so the open Show and its removed tools are
    /// never stale.
    func presentAddDrawer() {
        guard !isAlreadyOpen(AddDrawerViewController.self) else { return }
        presentationAnchor.present(
            AddDrawerViewController(groups: addDrawerGroups()), animated: true
        )
    }

    /// Media (Photos & Videos, Website, Web Video, PDF, Media Library) · Show tools
    /// (Slideshow … Template) · cards removed from the Show that can come back.
    /// With no Show open, Media also offers History and the Show tools are dimmed.
    func addDrawerGroups() -> [AddDrawerViewController.Group] {
        let albumId = libraryViewController.openShowId
        var groups = [
            AddDrawerViewController.Group(
                title: "Media", actions: addMenuMediaItems(albumId: albumId)
            ),
            AddDrawerViewController.Group(
                title: "Show Tools", actions: addMenuShowTools(albumId: albumId)
            )
        ]
        if let albumId {
            groups.append(AddDrawerViewController.Group(
                title: "Bring Back", actions: addMenuRestoreItems(albumId: albumId)
            ))
        }
        return groups
    }

    /// "Web Video" (the Mac's words). A web video is a website card whose link
    /// plays as video, so this is the Website sheet in its video mode.
    private func makeWebVideoAction(albumId: UUID?) -> UIAction {
        UIAction(
            title: "Web Video",
            image: UIImage(systemName: ThumbnailTypeIcon.webVideo.systemName)
        ) { [weak self] _ in
            self?.promptAddWebVideo(toAlbumId: albumId)
        }
    }

    private func addMenuMediaItems(albumId: UUID?) -> [UIAction] {
        let media = UIAction(
            title: "Photos & Videos",
            image: UIImage(systemName: "photo.on.rectangle")
        ) { [weak self] _ in
            self?.pendingSlideshowShowId = nil
            self?.pendingSlideshowName = nil
            self?.pendingAlbumId = albumId
            self?.showImportPicker()
        }
        let website = UIAction(
            title: "Website",
            image: UIImage(systemName: ThumbnailTypeIcon.website.systemName)
        ) { [weak self] _ in
            if let albumId {
                self?.promptAddWebsite(toAlbumId: albumId)
            } else {
                self?.promptAddWebsite()
            }
        }
        let pdf = UIAction(
            title: "PDF",
            image: UIImage(systemName: ThumbnailTypeIcon.pdf.systemName)
        ) { [weak self] _ in
            self?.pendingAlbumId = albumId
            self?.showPDFPicker()
        }
        let library = UIAction(
            title: "Media Library",
            image: UIImage(systemName: "square.grid.2x2")
        ) { [weak self] _ in
            self?.presentMediaLibrary()
        }
        var items: [UIAction] = [
            media, website, makeWebVideoAction(albumId: albumId), pdf, library
        ]
        // In a Show, Website opens the compose sheet (History is on that sheet).
        // Home keeps History for manage / open.
        if albumId == nil {
            items.append(UIAction(
                title: "History",
                image: UIImage(systemName: "clock.arrow.circlepath")
            ) { [weak self] _ in
                self?.presentPages()
            })
        }
        return items
    }

    private func addMenuShowTools(albumId: UUID?) -> [UIAction] {
        func tool(
            _ title: String, _ symbol: String, _ add: @escaping (iPhoneMainViewController, UUID) -> Void
        ) -> UIAction {
            let action = UIAction(title: title, image: UIImage(systemName: symbol)) { [weak self] _ in
                guard let self, let albumId else { return }
                add(self, albumId)
            }
            if albumId == nil { action.attributes = .disabled }
            return action
        }
        return [
            tool("Slideshow", ThumbnailTypeIcon.slideshow.systemName) { $0.promptNewSlideshow(inShowId: $1) },
            tool("Countdown", "timer") { $0.addCountdown(toShowId: $1) },
            // A Show can hold any number of Prompters, each with its own script.
            tool("Prompter", ThumbnailTypeIcon.prompter.systemName) { $0.addPrompter(toShowId: $1) },
            tool("Poll", "chart.bar.fill") { $0.libraryViewController.addLivePollCard(toShowId: $1) },
            tool("Q&A", "questionmark.bubble.fill") { $0.libraryViewController.addQACard(toShowId: $1) },
            tool("Slide", ThumbnailTypeIcon.slide.systemName) { $0.addSlide(toShowId: $1) },
            tool("Template…", ThumbnailTypeIcon.template.systemName) { $0.addTemplate(toShowId: $1) },
        ]
    }

    /// Camera, Screensaver, Background, PTZ … taken out of the Show.
    private func addMenuRestoreItems(albumId: UUID) -> [UIAction] {
        guard let album = LocalAlbumStore.shared.album(id: albumId) else { return [] }
        // The Prompter has its own entry with the Show tools.
        let missing = (album.missingToolTokens + album.addableOptionalToolTokens)
            .filter { $0 != ShowToolToken.prompter }
        return missing.compactMap { token in
            guard let title = ShowToolToken.title(for: token),
                  let image = ShowToolToken.systemImage(for: token)
            else { return nil }
            return UIAction(title: title, image: UIImage(systemName: image)) { _ in
                LocalAlbumStore.shared.showTool(token, albumId: albumId)
            }
        }
    }

    /// Image/video chooser when re-sending a purged Apple TV library item.
    private func presentResendMediaPicker() {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Image", style: .default) { [weak self] _ in
            self?.pendingAlbumId = nil
            self?.showImagePicker()
        })
        sheet.addAction(UIAlertAction(title: "Video", style: .default) { [weak self] _ in
            self?.pendingAlbumId = nil
            self?.showVideoPicker()
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.connectionManager.pendingRestoreId = nil
        })
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = headerBar.addAnchor
            popover.sourceRect = headerBar.addAnchor.bounds
        }
        present(sheet, animated: true)
    }

    /// Asks for the new Show's name and display (Standard 16:9 unless changed),
    /// then creates and opens it.
    func promptNewAlbum() {
        guard !isAlreadyOpen(NewShowViewController.self) else { return }
        let sheet = NewShowViewController.makeSheet { [weak self] name, display in
            self?.createLocalAlbum(
                name: name,
                orientation: display.orientation,
                screenSize: display.screenSize
            )
        }
        presentationAnchor.present(sheet, animated: true)
    }

    /// Creates the Show in `orientation` with its own `screenSize` (nil = standard)
    /// and opens it, which switches Display Mode and Screen Size to the Show's.
    func createLocalAlbum(
        name: String,
        orientation: ExternalOutputOrientation,
        screenSize: ShowScreenSize? = nil
    ) {
        do {
            let show = try LocalAlbumStore.shared.create(
                name: name, orientation: orientation, screenSize: screenSize
            )
            libraryViewController.openLocalAlbum(id: show.id)
        } catch {
            showAlert(title: "Couldn't Create Show", message: error.localizedDescription)
        }
    }

    /// Opens the document picker to import a PDF into the library / open Show.
    func showPDFPicker() {
        pendingDocumentKind = .pdf
        if pendingAlbumId == nil {
            pendingAlbumId = libraryViewController.openShowId
        }
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.pdf],
            asCopy: true
        )
        picker.delegate = self
        picker.allowsMultipleSelection = false
        presentSystemPicker(picker)
    }

    /// Opens the document picker to import audio into the Music library.
    func showAudioPicker() {
        pendingDocumentKind = .audio
        let picker = AddMusicDocumentPicker()
        picker.delegate = self
        presentSystemPicker(picker)
    }

    /// Creates an empty playlist from the Home dropdown Music menu.
    func promptNewPlaylist() {
        let alert = UIAlertController(
            title: "New Playlist", message: nil, preferredStyle: .alert
        )
        alert.addTextField {
            $0.placeholder = "Name"
            $0.autocapitalizationType = .words
            UserDisplayName.configureTextField($0)
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Create", style: .default) { [weak self] _ in
            let name = alert.textFields?.first?.text ?? ""
            do {
                _ = try AudioPlaylistStore.shared.create(name: name)
                self?.presentAudioLibrary()
            } catch {
                self?.showAlert(
                    title: "Couldn't Create Playlist",
                    message: error.localizedDescription
                )
            }
        })
        alert.preferConfirmAction()
        present(alert, animated: true)
    }

    /// Compose-first Website add (URL + Title, History suggestions).
    func promptAddWebsite() {
        presentAddWebsite(targetShowId: nil)
    }

    /// Compose sheet; Add / a History suggestion joins the Show as a card.
    func promptAddWebsite(toAlbumId albumId: UUID) {
        presentAddWebsite(targetShowId: albumId)
    }

    /// The Website sheet in its video mode: takes a YouTube / Vimeo / video file link.
    /// With no Show open the link is saved to History, like a website.
    func promptAddWebVideo(toAlbumId albumId: UUID?) {
        presentAddWebsite(targetShowId: albumId, kind: .webVideo)
    }

    /// Presents or reuses the Website compose sheet (one at a time).
    private func presentAddWebsite(
        targetShowId: UUID?,
        kind: AddWebsiteViewController.Kind = .website
    ) {
        let reveal: (UUID) -> Void = { [weak self] pageId in
            self?.libraryViewController.revealAddedShowMember(id: pageId.uuidString)
        }
        if let open = openController(ofType: AddWebsiteViewController.self),
           open.kind == kind {
            open.onAdded = reveal
            open.navigationController?.popToViewController(open, animated: true)
            return
        }
        if let history = openController(ofType: WebPagesViewController.self),
           let nav = history.navigationController {
            history.onAdded = reveal
            let compose = AddWebsiteViewController(targetShowId: targetShowId, kind: kind)
            compose.onAdded = reveal
            nav.pushViewController(compose, animated: true)
            return
        }
        let compose = AddWebsiteViewController(targetShowId: targetShowId, kind: kind)
        compose.onAdded = reveal
        let nav = UINavigationController(rootViewController: compose)
        nav.modalPresentationStyle = .formSheet
        presentationAnchor.present(nav, animated: true)
    }

    /// Topmost presented controller so sheets/pickers appear above album modals.
    var presentationAnchor: UIViewController {
        var top: UIViewController = self
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }

    /// Presents a system picker above whatever is already on screen — one at a time.
    ///
    /// Pickers go through `presentationAnchor`, which walks *past* an open picker, so
    /// UIKit's own refusal to present twice never fires: a second tap on a control that
    /// opens one (the Background tile with no image saved yet, a Show's add tile) stacks a
    /// second copy, and dismissing it reveals the first still sitting there. Bailing
    /// also leaves `isShowingPicker` and the pending-intent flags as the first tap set
    /// them, which is what the picker that is actually open still needs.
    private func presentSystemPicker(_ picker: UIViewController) {
        guard !isAlreadyOpen(PHPickerViewController.self),
              !isAlreadyOpen(UIDocumentPickerViewController.self) else { return }
        // Keeps the Apple TV connection alive while the picker is up.
        isShowingPicker = true
        presentationAnchor.present(picker, animated: true)
    }

    /// Opens Photos multi-select (images + videos) for adding into a Show.
    func promptAddMedia(toAlbumId albumId: UUID) {
        pendingSlideshowShowId = nil
        pendingSlideshowName = nil
        pendingAlbumId = albumId
        showImportPicker()
    }

    /// Names a Slideshow, then opens an images-only multi-select picker.
    func promptNewSlideshow(inShowId showId: UUID) {
        let alert = UIAlertController(
            title: "New Slideshow", message: nil, preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = SlideshowStore.shared.nextName(forShowId: showId)
            field.autocapitalizationType = .words
            UserDisplayName.configureTextField(field)
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Next", style: .default) { [weak self] _ in
            let name = alert.textFields?.first?.text ?? ""
            // Blank is fine: the store names it "Slideshow NN" when it is created.
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            self?.pendingAlbumId = nil
            self?.pendingSlideshowShowId = showId
            self?.pendingSlideshowName = trimmed
            self?.showSlideshowImagePicker()
        })
        alert.preferConfirmAction()
        present(alert, animated: true)
    }

    /// Adds a Prompter tile to the Show and opens it so the script can be written.
    ///
    /// The first Prompter uses the Show's own script (shared with the Mac, and kept
    /// if the tile was removed earlier); each further one gets a fresh, empty script.
    func addPrompter(toShowId showId: UUID) {
        guard let added = LocalAlbumStore.shared.addPrompter(toShowId: showId) else { return }
        libraryViewController.revealAddedShowMember(id: added.token)
        libraryViewController.presentPrompterOperator(scriptId: added.scriptId)
    }

    /// Configure-first Countdown add: duration, size & placement, background, and
    /// ending are chosen on a sheet; Add appends the tile to this Show.
    func addCountdown(toShowId showId: UUID) {
        guard !isAlreadyOpen(AddCountdownViewController.self) else { return }
        let compose = AddCountdownViewController(showId: showId)
        compose.onAdded = { [weak self] countdownId in
            self?.libraryViewController.revealAddedShowMember(
                id: ShowCountdownToken.token(for: countdownId)
            )
        }
        let nav = UINavigationController(rootViewController: compose)
        nav.modalPresentationStyle = .formSheet
        presentationAnchor.present(nav, animated: true)
    }

    /// Multi-select Photos picker for Show import. Images skip crop; a single
    /// video still goes through thumbnail/crop confirm.
    func showImportPicker() {
        var config = PHPickerConfiguration()
        config.selectionLimit = 0
        config.filter = .any(of: [.images, .videos])
        // Hand videos over as they are. The default converts them to an older
        // format first, which takes far longer than the copy.
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presentSystemPicker(picker)
    }

    /// Images-only multi-select from Photos. Skips crop and confirm.
    func showAddImagePicker() {
        var config = PHPickerConfiguration()
        config.selectionLimit = 0
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presentSystemPicker(picker)
    }

    /// Images-only multi-select for creating a Slideshow.
    func showSlideshowImagePicker() {
        showAddImagePicker()
    }

    /// Single-image Photos picker (Background tile, re-send).
    func showImagePicker() {
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presentSystemPicker(picker)
    }

    /// Opens Photos to pick a still for the home-grid Background tile.
    func showLogoPicker() {
        pendingLogoPick = true
        pendingScreensaverPick = false
        showImagePicker()
    }

    /// Opens Photos to replace Screensaver with an image or video.
    func showScreensaverPicker() {
        pendingScreensaverPick = true
        pendingLogoPick = false
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .any(of: [.images, .videos])
        // Hand videos over as they are. The default converts them to an older
        // format first, which takes far longer than the copy.
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presentSystemPicker(picker)
    }

    func showVideoPicker() {
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .videos
        // Hand videos over as they are. The default converts them to an older
        // format first, which takes far longer than the copy.
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presentSystemPicker(picker)
    }

    @objc func cancelButtonTapped() {
        // Cancel the current transfer
        connectionManager.cancelCurrentTransfer()

        // Reset UI
        hideTransferUI()
        showPresentationToast("Transfer cancelled", duration: 3.0)
    }

    private func showTransferUI() {
        showTransferStatus("Preparing to send…")
        UIView.animate(withDuration: 0.3) {
            self.cancelButton.alpha = 1.0
        }
        cancelButton.isHidden = false

        // Disable the "+" button while sending.
        headerBar.setAddEnabled(false)
    }

    /// Held toast for an in-flight transfer, centered so it clears the Cancel button.
    /// Updates in place as progress arrives; ends with `hideTransferUI()`.
    func showTransferStatus(_ message: String) {
        showPresentationToast(message, duration: nil, centeredIn: view)
    }

    /// Clears transfer chrome. Call before the outcome toast so that toast survives.
    func hideTransferUI() {
        removePresentationToastIfPresent()
        UIView.animate(withDuration: 0.3) {
            self.cancelButton.alpha = 0
        } completion: { _ in
            self.cancelButton.isHidden = true
            // Adding is always available (offline additions upload later), so re-enable
            // the "+" button regardless of connection state.
            self.headerBar.setAddEnabled(true)

            // Clean up temp file when transfer UI is hidden
            if let tempURL = self.currentTempFileURL {
                self.cleanupTempFile(at: tempURL)
                self.currentTempFileURL = nil
            }
        }
    }

    /// Adds a picked/confirmed media file to the library, then either sends it to the
    /// connected Apple TV or queues it for upload if none is connected.
    ///
    /// The item is shown in the grid right away and its full-resolution copy is kept in
    /// `LocalMediaStore` (keyed by the canonical file name, which becomes its library id).
    /// When a TV later connects, `PendingUploadStore` entries are flushed automatically.
    ///
    /// - Parameters:
    ///   - toAlbumId: Explicit Show membership. When nil, uses then clears `pendingAlbumId`.
    ///   - sendIfConnected: When false, only queues locally (batch import flushes later).
    ///   - ownerShowId: CloudKit Show link when the file is not a Show member
    ///     (slideshow slides).
    /// Adds media to the library. Returns the canonical library id.
    @discardableResult
    func addMedia(
        localURL: URL,
        isVideo: Bool,
        thumbnail: UIImage?,
        duration: Double,
        toAlbumId: UUID? = nil,
        sendIfConnected: Bool = true,
        ownerShowId: UUID? = nil,
        usesPendingAlbum: Bool = true
    ) -> String {
        // Match on-disk naming (UUID hyphens → underscores) so orphan recovery won't
        // re-add the same file under a second id.
        let id = LocalMediaStore.canonicalFileName(forId: localURL.lastPathComponent)
        var namedURL = localURL
        if localURL.lastPathComponent != id {
            let renamed = FileManager.default.temporaryDirectory.appendingPathComponent(id)
            try? FileManager.default.removeItem(at: renamed)
            // A move within the temp directory is a rename. This used to copy, on the
            // main thread, so adding a large video stalled the UI for the whole copy;
            // the original was deleted straight after, so nothing relied on it.
            if (try? FileManager.default.moveItem(at: localURL, to: renamed)) != nil {
                namedURL = renamed
            } else {
                do {
                    try FileManager.default.copyItem(at: localURL, to: renamed)
                    cleanupTempFile(at: localURL)
                    namedURL = renamed
                } catch {
                    // Fall back to the original temp path; LocalMediaStore still keys by `id`.
                }
            }
        }

        LocalMediaStore.shared.store(fileURL: namedURL, forId: id) { stored in
            guard stored else { return }
            TVLibraryStore.shared.retryThumbnailIfMissing(for: id)
        }

        let item = LibraryItemDTO(id: id,
                                  name: id,
                                  isVideo: isVideo,
                                  duration: duration,
                                  isLooping: isVideo ? false : nil,
                                  isMuted: isVideo ? false : nil,
                                  isAvailable: true)
        let membershipId = toAlbumId ?? (usesPendingAlbum ? pendingAlbumId : nil)
        TVLibraryStore.shared.addLocalItem(
            item,
            thumbnail: thumbnail,
            showId: membershipId ?? ownerShowId
        )

        if let albumId = membershipId {
            LocalAlbumStore.shared.add(itemId: id, toAlbumId: albumId)
        }
        if toAlbumId == nil, usesPendingAlbum {
            pendingAlbumId = nil
        }

        guard sendIfConnected, isConnected() else { return id }

        if isVideo {
            sendMediaToAppleTV(namedURL)
        } else {
            currentTempFileURL = namedURL
            showTransferUI()
            if !connectionManager.sendImage(at: namedURL) {
                hideTransferUI()
                showPresentationToast("Failed to send image. Please try again.")
                cleanupTempFile(at: namedURL)
                currentTempFileURL = nil
            }
        }
        return id
    }

    func sendMediaToAppleTV(_ mediaURL: URL) {
        // Remove aspect ratio check: allow all videos
        // Show transfer UI
        showTransferUI()
        // Send the media
        let success = connectionManager.sendVideoData(mediaURL)
        if !success {
            hideTransferUI()
            showPresentationToast("Failed to send media")
        }
    }

    func sendImageToAppleTV(_ image: UIImage) {
        // Large stills encode off the main thread; no status toast — add is local-first
        // and Multipeer progress (when linked) already surfaces via transfer UI.
        let largestSide = max(image.size.width, image.size.height)
        let isLargeImage = largestSide > 3840
        let processQueue = isLargeImage ? DispatchQueue.global(qos: .userInitiated) : DispatchQueue.main

        processQueue.async {
            let tempDir = FileManager.default.temporaryDirectory
            guard let still = MediaValidator.stillData(for: image, jpegQuality: 0.7) else {
                DispatchQueue.main.async {
                    self.hideTransferUI()
                    self.showPresentationToast("Failed to prepare image for sending")
                }
                return
            }

            let fileURL = tempDir.appendingPathComponent(
                "temp_image_\(UUID().uuidString).\(still.fileExtension)"
            )
            do {
                try still.data.write(to: fileURL)
            } catch {
                DispatchQueue.main.async {
                    self.hideTransferUI()
                    self.showPresentationToast("Failed to save image for sending")
                }
                return
            }

            DispatchQueue.main.async {
                self.addMedia(localURL: fileURL, isVideo: false, thumbnail: image, duration: 0)
            }
        }
    }
}
