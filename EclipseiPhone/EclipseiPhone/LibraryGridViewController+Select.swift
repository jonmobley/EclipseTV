//
//  LibraryGridViewController+Select.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Select (Show mode multi-select)

extension LibraryGridViewController {

    /// Enters multi-select for the open Show's surface tiles.
    /// - Parameter seedId: Membership / tool id to pre-select (from the ⋯ that opened Select).
    func beginSelecting(seedId: String?) {
        guard isShowMode, !isSelecting else { return }
        if isArranging {
            cancelArranging()
        }
        endLiveFilter()
        isSelecting = true
        liveFilterButton.isHidden = true
        selectedShowItemIds = []
        if let seedId, isShowSelectionIdSelectable(seedId) {
            selectedShowItemIds.insert(seedId)
        }
        reloadForSelectChange()
        notifySelectChrome()
        Haptics.impactRigid()
        showPresentationToast("Select items, then use Actions")
    }

    /// Leaves select mode without applying a bulk action.
    func cancelSelecting() {
        guard isSelecting else { return }
        endSelectMode()
    }

    /// Checkmark / empty-circle chrome for a Show tile while selecting.
    func applySelectAppearance(to cell: LibraryThumbnailCell, at indexPath: IndexPath) {
        guard isSelecting, isShowMode,
              homeSection(at: indexPath.section) == .shows else {
            return
        }
        let items = openShowGridItems
        guard items.indices.contains(indexPath.item) else { return }
        let item = items[indexPath.item]
        let selectable = isShowGridItemSelectable(item)
        let id = item.selectionId
        let selected = id.map { selectedShowItemIds.contains($0) } ?? false
        cell.setShowSelectMode(
            enabled: true,
            isSelected: selected,
            isSelectable: selectable
        )
        // Live surface tiles can't be checked — dim them like arrange pins.
        cell.alpha = (id != nil && !selectable) ? 0.45 : 1
    }

    /// Toggles selection for a Show-grid tap while in select mode.
    /// - Returns: `true` when the tap was consumed (caller should skip go-live).
    @discardableResult
    func handleSelectModeTap(at indexPath: IndexPath) -> Bool {
        guard isSelecting else { return false }
        let items = openShowGridItems
        guard items.indices.contains(indexPath.item) else { return true }
        let item = items[indexPath.item]
        guard isShowGridItemSelectable(item),
              let id = item.selectionId else { return true }
        if selectedShowItemIds.contains(id) {
            selectedShowItemIds.remove(id)
        } else {
            selectedShowItemIds.insert(id)
        }
        if let cell = collectionView.cellForItem(at: indexPath) as? LibraryThumbnailCell {
            applySelectAppearance(to: cell, at: indexPath)
        }
        notifySelectChrome()
        Haptics.selection()
        return true
    }

    /// Removes every selected member / tool / card from the open Show, with Undo.
    ///
    /// Plain media and tools only leave the Show, so they go at once. Countdowns
    /// and polls are deleted, so the operator is asked first; either way Undo
    /// brings everything back (`removeFromShowWithUndo`).
    func confirmBulkRemoveFromShow() {
        guard isSelecting, let showId = openShowId else { return }
        let ids = Array(selectedShowItemIds)
        guard !ids.isEmpty else { return }
        let deletesCards = ids.contains {
            ShowCountdownToken.countdownId(from: $0) != nil
                || ShowLivePollToken.livePollId(from: $0) != nil
                || ShowTemplateToken.templateId(from: $0) != nil
        }
        guard deletesCards else {
            endSelectMode()
            removeFromShowWithUndo(ids, showId: showId)
            return
        }
        askToDelete(
            title: ids.count == 1 ? "Remove Item?" : "Remove \(ids.count) Items?",
            message: "Selected items leave this Show. Media stays in your library.",
            actionTitle: "Remove"
        ) { [weak self] in
            guard let self else { return }
            self.endSelectMode()
            // Template cards are deleted outright (no pending-delete path for them
            // yet); everything else leaves with Undo.
            var others: [String] = []
            for id in ids {
                if let templateId = ShowTemplateToken.templateId(from: id) {
                    TemplateCardStore.shared.delete(id: templateId)
                } else {
                    others.append(id)
                }
            }
            self.removeFromShowWithUndo(others, showId: showId)
        }
    }

    /// Builds the header Actions menu for the current selection count.
    func selectActionsMenu() -> UIMenu? {
        guard isSelecting, !selectedShowItemIds.isEmpty else { return nil }
        let count = selectedShowItemIds.count
        let ids = Array(selectedShowItemIds)
        var children: [UIMenuElement] = [copyToShowMenu(ids: ids)]
        if let slideshow = createSlideshowAction() {
            children.append(slideshow)
        }
        children.append(UIAction(
            title: count == 1 ? "Remove" : "Remove \(count) Items",
            image: UIImage(systemName: "folder.badge.minus"),
            attributes: .destructive
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.confirmBulkRemoveFromShow() }
        })
        return UIMenu(children: children)
    }

    /// Drops ids that are no longer in the Show or became live.
    func pruneShowSelection() {
        guard isSelecting else { return }
        let before = selectedShowItemIds.count
        selectedShowItemIds = Set(
            selectedShowItemIds.filter { isShowSelectionIdSelectable($0) }
        )
        if selectedShowItemIds.count != before {
            notifySelectChrome()
        }
    }

    /// True when this surface id can be checked (present, not live).
    func isShowSelectionIdSelectable(_ id: String) -> Bool {
        guard let item = openShowGridItems.first(where: { $0.selectionId == id })
        else { return false }
        return isShowGridItemSelectable(item)
    }

    /// Surface members / tools that are not currently live.
    func isShowGridItemSelectable(_ item: ShowGridItem) -> Bool {
        guard item.selectionId != nil else { return false }
        return !isShowGridItemLive(item)
    }

    /// Whether this tile carries the blue live stroke.
    ///
    /// One resolved program, one stroke: an operator matches the director's
    /// snapshot, every other device matches the program resolved from its own
    /// live-state stores. Per-tile predicates that each read a different store
    /// are what let two tiles claim live at the same time. Practice reaches the
    /// poll card through the resolver's `practicePollMembershipId`, not a case here.
    func isShowGridItemLive(_ item: ShowGridItem) -> Bool {
        if case .template(let card) = item {
            return LiveOverlayController.shared.isLive(.template(card.id))
        }
        if case .media(let media) = item, MediaOverlayStore.shared.entry(for: media.id) != nil {
            return LiveOverlayController.shared.isLive(.media(media.id))
        }
        if ShowLiveSession.shared.isRemoteOperator {
            return isShowGridItemLiveRemotely(item)
        }
        guard let program = resolvedShowProgram else {
            // Nothing picked: the TV (or Practice) falls back to the Screensaver,
            // and the hero shows it, so its tile says so too (owner's call
            // 2026-11-26: a hero showing an unlit tile was confusing).
            if case .screensaver = item { return isScreensaverFallbackOnProgram }
            return false
        }
        return program.matches(
            item, cameraPresetFrameIds: cameraPresetFrameIds(for: item)
        )
    }

    /// Nothing is picked and the Screensaver fills the screen by itself: with
    /// AirPlay connected, or in Practice Mode with no Apple TV. Same rule the hero
    /// uses for its fallback (`refreshLiveHeader`).
    var isScreensaverFallbackOnProgram: Bool {
        let mgr = ExternalDisplayManager.shared
        guard !mgr.isOverlayLive,
              store.currentId.flatMap({ store.item(id: $0) }) == nil else { return false }
        return mgr.isConnected || (prefersDisconnectedLivePreview && !store.isOnline)
    }

    /// Preset frames on the open Show, needed only to decide the plain Camera tile.
    ///
    /// Every other tile skips the surface walk: this runs per cell while scrolling.
    func cameraPresetFrameIds(for item: ShowGridItem) -> Set<String> {
        guard case .camera = item, let openShow else { return [] }
        return ShowCameraPresetToken.frameIds(in: openShow.surfaceIds ?? [])
    }

    // MARK: - Private

    /// Nested Show list so destinations appear inside Actions, not a second sheet.
    private func copyToShowMenu(ids: [String]) -> UIMenuElement {
        let groups = copyToShowDestinationGroups()
        guard !groups.isEmpty else {
            return UIAction(
                title: "Copy to Show",
                subtitle: "No other Shows",
                image: UIImage(systemName: "folder.badge.plus"),
                attributes: .disabled
            ) { _ in }
        }
        return UIMenu(
            title: "Copy to Show",
            image: UIImage(systemName: "folder.badge.plus"),
            children: groups.map { group in
                UIMenu(
                    title: "",
                    options: .displayInline,
                    children: group.map { show in
                        UIAction(
                            title: show.name,
                            image: UIImage(systemName: show.showPickerIconName)
                        ) { [weak self] _ in
                            self?.copySelection(ids, toAlbumId: show.id)
                        }
                    }
                )
            }
        )
    }

    private func copyToShowDestinationGroups() -> [[LocalAlbum]] {
        guard let openId = openShowId else { return [] }
        return ShowCopyDestinations.grouped(
            albums: LocalAlbumStore.shared.albums,
            excluding: openId,
            activeOrientation: ExternalOutputSettings.orientation
        )
    }

    private func copySelection(_ ids: [String], toAlbumId albumId: UUID) {
        endSelectMode()
        for id in ids {
            if let sourceShowId = openShowId,
               let sourceScriptId = ShowToolToken.prompterScriptId(from: id, showId: sourceShowId) {
                // A copied Prompter gets its own script with the same text, so editing
                // one Show's copy never changes the other's.
                let text = PrompterScriptStore.shared.script(forShowId: sourceScriptId)
                if let added = LocalAlbumStore.shared.addPrompter(
                    toShowId: albumId, reuseKeptScript: text.isEmpty
                ), !text.isEmpty {
                    PrompterScriptStore.shared.setScript(text, forShowId: added.scriptId)
                }
            } else if ShowToolToken.isTool(id) {
                LocalAlbumStore.shared.showTool(id, albumId: albumId)
            } else if id.hasPrefix(ShowToolToken.prefix) {
                // A tool this build doesn't know (or a malformed one): never a media member.
                continue
            } else if let countdownId = ShowCountdownToken.countdownId(from: id),
                      let source = CountdownStore.shared.countdown(id: countdownId) {
                _ = try? CountdownStore.shared.create(
                    name: source.name,
                    showId: albumId,
                    duration: source.duration,
                    layout: source.layout,
                    background: source.background
                )
            } else if let templateId = ShowTemplateToken.templateId(from: id),
                      let source = TemplateCardStore.shared.card(id: templateId) {
                TemplateCardStore.shared.create(
                    config: source.config, name: source.name, showId: albumId
                )
            } else if let livePollId = ShowLivePollToken.livePollId(from: id),
                      let source = LivePollStore.shared.poll(id: livePollId) {
                LivePollStore.shared.create(
                    pollId: source.pollId,
                    title: source.title,
                    questionCount: source.questionCount,
                    showId: albumId
                )
            } else {
                LocalAlbumStore.shared.add(itemId: id, toAlbumId: albumId)
            }
        }
        let name = LocalAlbumStore.shared.album(id: albumId)?.name ?? "Show"
        showPresentationToast("Copied to \(name)")
        Haptics.success()
    }

    /// Leaves select mode after a bulk action applies.
    func endSelectMode() {
        isSelecting = false
        selectedShowItemIds = []
        reloadForSelectChange()
        notifySelectChrome()
    }

    /// Cross-fades into/out of select mode with thumbnail pins held warm.
    private func reloadForSelectChange() {
        UIView.transition(
            with: collectionView,
            duration: 0.2,
            options: .transitionCrossDissolve
        ) {
            self.reloadLibraryGrid()
        }
    }

    private func notifySelectChrome() {
        onSelectingChanged?(isSelecting)
    }
}
