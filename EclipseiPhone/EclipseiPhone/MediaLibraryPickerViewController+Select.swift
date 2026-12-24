//
//  MediaLibraryPickerViewController+Select.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Select (multi-select, like a Show's)

extension MediaLibraryPickerViewController {

    /// The "Select…" row in a tile's ⋯ menu.
    /// - Parameter item: The tile whose menu it is; it starts out checked.
    func selectAction(seed item: Item) -> UIAction {
        UIAction(
            title: "Select…",
            image: UIImage(systemName: "checkmark.circle")
        ) { [weak self] _ in
            self?.beginSelecting(seed: item)
        }
    }

    /// Enters multi-select. Not offered while picking for a Show, which is one already.
    func beginSelecting(seed: Item?) {
        guard !isAddToShowMode, !isSelecting else { return }
        isSelecting = true
        selected = []
        if let seed, items.contains(seed) {
            selected.insert(seed)
        }
        selectionModeDidChange()
        Haptics.impactRigid()
        showPresentationToast("Select items, then use Actions")
    }

    /// Leaves multi-select (Done, a bulk action, or leaving the page).
    @objc func endSelecting() {
        guard isSelecting else { return }
        isSelecting = false
        selected = []
        selectionModeDidChange()
    }

    /// Checks or unchecks a tapped tile.
    func toggleSelection(for item: Item, at indexPath: IndexPath) {
        if selected.contains(item) {
            selected.remove(item)
        } else {
            selected.insert(item)
        }
        if let cell = collectionView.cellForItem(at: indexPath) as? LibraryThumbnailCell {
            applySelectionAppearance(to: cell, item: item)
        }
        selectionDidChange()
        Haptics.selection()
    }

    /// Check circle in select mode, or the Add-to-Show tick otherwise.
    func applySelectionAppearance(to cell: LibraryThumbnailCell, item: Item) {
        let isSelected = selected.contains(item)
        if isSelecting {
            cell.setShowSelectMode(enabled: true, isSelected: isSelected, isSelectable: true)
        } else {
            cell.setPickerSelected(isSelected)
        }
        cell.accessibilityTraits = isSelected ? [.selected] : []
    }

    /// Tells whoever draws Done and Actions (the Home header, or this page's bar).
    func selectionDidChange() {
        if isHomeTabPage {
            onSelectingChanged?(isSelecting, selectActionsMenu())
        } else {
            updateRightBarButtons(searchActive: navigationItem.searchController != nil)
        }
    }

    /// Done and Actions for the navigation bar, where the Home header is not above.
    var selectionBarButtons: [UIBarButtonItem] {
        let done = UIBarButtonItem(
            title: "Done", style: .done, target: self, action: #selector(endSelecting)
        )
        guard let menu = selectActionsMenu() else { return [done] }
        let actions = UIBarButtonItem(title: "Actions", menu: menu)
        actions.accessibilityLabel = "Selection actions"
        return [done, actions]
    }

    /// Add to Show and Delete for what is checked; nil with nothing checked.
    func selectActionsMenu() -> UIMenu? {
        let chosen = selectedInGridOrder
        guard isSelecting, !chosen.isEmpty else { return nil }
        let count = chosen.count
        return UIMenu(children: [
            addSelectionToShowMenu(chosen),
            UIAction(
                title: count == 1 ? "Delete" : "Delete \(count) Items",
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                DispatchQueue.main.async { self?.confirmDeleteSelection() }
            }
        ])
    }

    var selectedInGridOrder: [Item] {
        items.filter { selected.contains($0) }
    }

    private func selectionModeDidChange() {
        collectionView.reloadData()
        selectionDidChange()
    }

    // MARK: - Add to Show

    private func addSelectionToShowMenu(_ chosen: [Item]) -> UIMenuElement {
        let groups = ShowCopyDestinations.grouped(
            albums: LocalAlbumStore.shared.albums,
            activeOrientation: ExternalOutputSettings.orientation
        )
        guard !groups.isEmpty else {
            return UIAction(
                title: "Add to Show",
                subtitle: "No Shows",
                image: UIImage(systemName: "folder.badge.plus"),
                attributes: .disabled
            ) { _ in }
        }
        return UIMenu(
            title: "Add to Show",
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
                            self?.addSelection(chosen, to: show)
                        }
                    }
                )
            }
        )
    }

    private func addSelection(_ chosen: [Item], to show: LocalAlbum) {
        let ids = chosen.map(\.membershipId)
        let finish = { [weak self] in
            for id in ids {
                LocalAlbumStore.shared.add(itemId: id, toAlbumId: show.id)
            }
            self?.endSelecting()
            self?.showPresentationToast("Added to \(show.name)")
            Haptics.success()
        }
        if AlreadyInShowAlert.needsConfirmation(
            selectedIds: ids, memberIds: Set(show.itemIds)
        ) {
            AlreadyInShowAlert.present(from: self, onContinue: finish)
            return
        }
        finish()
    }

    // MARK: - Delete

    private func confirmDeleteSelection() {
        let chosen = selectedInGridOrder
        guard !chosen.isEmpty else { return }
        let hasMedia = chosen.contains {
            if case .media = $0 { return true }
            return false
        }
        // Held strongly: the delete runs after this page may have closed.
        let perform = onPerformDelete
        askToDelete(
            title: chosen.count == 1 ? "Delete?" : "Delete \(chosen.count) Items?",
            message: Self.selectionDeleteMessage(
                hasMedia: hasMedia, isLinked: onIsEclipseTVLinked?() ?? false
            )
        ) { [weak self] in
            self?.deleteWithUndo(chosen, perform: perform)
        }
    }

    static func selectionDeleteMessage(hasMedia: Bool, isLinked: Bool) -> String {
        let base = "Selected items are removed from Library and every Show."
        guard hasMedia else { return base }
        return base + (isLinked
            ? " Photos and videos are also removed from your Apple TV."
            : " Your Apple TV deletes its copies the next time it's linked.")
    }

    /// Hides every chosen item behind one Undo toast; the deletes run when it goes.
    private func deleteWithUndo(_ chosen: [Item], perform: ((String) -> Void)?) {
        endSelecting()
        let keys = chosen.map { PendingDeletes.Key.libraryItem($0.membershipId) }
        for (item, key) in zip(chosen, keys) {
            PendingDeletes.shared.schedule(key) { [weak self] in
                switch item {
                case .media(let id):
                    perform?(id)
                    self?.reload()
                case .pdf(let id):
                    let manager = ExternalDisplayManager.shared
                    if manager.isPDFLive, manager.livePDFDocumentId == id {
                        manager.stopPDFAndRestoreLibrary()
                    }
                    PDFStore.shared.remove(id: id)
                }
            }
        }
        Haptics.success()
        let message = chosen.count == 1
            ? "Deleted from Library" : "Deleted \(chosen.count) items from Library"
        showUndoToast(message) { [weak self] in
            let restored = keys.filter { PendingDeletes.shared.cancel($0) }
            if restored.isEmpty {
                self?.showPresentationToast("Already deleted")
            }
        }
    }
}
