//
//  AudioLibraryViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// Lists playlists and imported tracks for ambient music playback.
final class AudioLibraryViewController: UITableViewController {

    private enum Section: Int, CaseIterable {
        case playlists
        case tracks
    }

    private let trackStore = AudioStore.shared
    private let playlistStore = AudioPlaylistStore.shared
    private let player = AudioPlayerController.shared
    private let cellReuseId = "audioCell"
    private var lastPlayerRowState: AudioPlayerController.RowState?
    /// When true, lives as the home Music page (swipe from Library) instead of a modal.
    private let isEmbedded: Bool
    private lazy var addBarButton = UIBarButtonItem(
        systemItem: .add, menu: makeAddMenu()
    )

    var onAddMusic: (() -> Void)?
    /// Invoked by the embedded back control to return to the Library page.
    var onRequestClose: (() -> Void)?

    /// Text the list is filtered by (the home screen's search field on the Music
    /// tab). Reordering works on the whole list, so searching ends it.
    var searchQuery = "" {
        didSet {
            guard searchQuery != oldValue, isViewLoaded else { return }
            if isSearching, isEditing {
                setEditing(false, animated: false)
            }
            tableView.reloadData()
        }
    }

    private var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func matchesSearch(_ name: String) -> Bool {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.range(
            of: needle, options: [.caseInsensitive, .diacriticInsensitive]
        ) != nil
    }

    /// Playlists on screen: all of them, or the ones matching the search.
    private var shownPlaylists: [AudioPlaylist] {
        isSearching
            ? playlistStore.playlists.filter { matchesSearch($0.name) }
            : playlistStore.playlists
    }

    /// Tracks on screen, in the chosen sort: all of them, or the ones matching the search.
    private var shownTracks: [AudioTrack] {
        let sorted = MusicTrackSort.current.sorted(trackStore.tracks)
        return isSearching ? sorted.filter { matchesSearch($0.title) } : sorted
    }

    /// Called when reordering starts or ends, so a host that hides this page's bar
    /// can bring it back for Done.
    var onEditingChanged: (() -> Void)?

    /// When false, hides the embedded Library back chevron (split or drawer).
    var showsEmbeddedBackButton = true {
        didSet {
            guard showsEmbeddedBackButton != oldValue else { return }
            updateLeftBarButton()
        }
    }

    /// Extra bottom inset reserved for the home mini player.
    var miniPlayerBottomInset: CGFloat = 0 {
        didSet {
            guard miniPlayerBottomInset != oldValue else { return }
            tableView.contentInset.bottom = miniPlayerBottomInset
            tableView.verticalScrollIndicatorInsets.bottom = miniPlayerBottomInset
        }
    }

    // MARK: - Lifecycle

    /// - Parameter embedded: Home pager page (no Done); modal keeps a Done button.
    init(embedded: Bool = false) {
        self.isEmbedded = embedded
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Music"
        navigationItem.largeTitleDisplayMode = .never
        updateLeftBarButton()
        updateRightBarButton()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: cellReuseId)
        tableView.register(
            MusicSectionHeaderView.self,
            forHeaderFooterViewReuseIdentifier: MusicSectionHeaderView.reuseId
        )
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 52
        editButtonItem.accessibilityHint = "Reorder tracks"

        let names: [Notification.Name] = [
            AudioStore.didChangeNotification,
            AudioPlaylistStore.didChangeNotification
        ]
        for name in names {
            NotificationCenter.default.addObserver(
                self, selector: #selector(reload), name: name, object: nil
            )
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(playerDidChange),
            name: AudioPlayerController.didChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(sortDidChange),
            name: MusicTrackSort.didChangeNotification, object: nil
        )
    }

    /// Dragging rows only means something in Custom Order, so any other sort ends it.
    @objc private func sortDidChange() {
        if isEditing, !MusicTrackSort.current.allowsManualOrder {
            setEditing(false, animated: false)
        } else {
            tableView.reloadData()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        lastPlayerRowState = player.rowState
        tableView.reloadData()
    }

    /// Configures Close (modal) or Library back (embedded pager) / none (split or drawer).
    private func updateLeftBarButton() {
        if isEmbedded {
            guard showsEmbeddedBackButton else {
                navigationItem.leftBarButtonItem = nil
                return
            }
            let back = UIBarButtonItem(
                image: UIImage(systemName: "chevron.left"),
                style: .plain,
                target: self,
                action: #selector(closeTapped)
            )
            back.accessibilityLabel = "Back to Home"
            navigationItem.leftBarButtonItem = back
        } else {
            navigationItem.leftBarButtonItem = UIBarButtonItem(
                barButtonSystemItem: .close, target: self, action: #selector(doneTapped)
            )
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Actions

    @objc private func doneTapped() {
        dismiss(animated: true)
    }

    @objc private func closeTapped() {
        onRequestClose?()
    }

    @objc private func reload() {
        guard isViewLoaded, tableView.window != nil else { return }
        lastPlayerRowState = player.rowState
        tableView.reloadData()
    }

    /// Playback ticks leave rows alone so an open ⋯ menu stays open.
    @objc private func playerDidChange() {
        guard player.rowState != lastPlayerRowState else { return }
        reload()
    }

    /// Add Music / New Playlist: this page's "+" and the Home header's "+"
    /// on the Music tab.
    func makeAddMenu() -> UIMenu {
        UIMenu(children: [
            UIAction(
                title: "Add Music",
                image: UIImage(systemName: "music.note")
            ) { [weak self] _ in
                self?.onAddMusic?()
            },
            UIAction(
                title: "New Playlist",
                image: UIImage(systemName: "music.note.list")
            ) { [weak self] _ in
                self?.promptNewPlaylist()
            },
        ])
    }

    private func promptNewPlaylist() {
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
                let playlist = try AudioPlaylistStore.shared.create(name: name)
                self?.openPlaylist(playlist)
            } catch {
                self?.presentError(error, title: "Couldn't Create Playlist")
            }
        })
        alert.preferConfirmAction()
        present(alert, animated: true)
    }

    private func openPlaylist(_ playlist: AudioPlaylist) {
        let detail = AudioPlaylistDetailViewController(playlistId: playlist.id)
        navigationController?.pushViewController(detail, animated: true)
    }

    private func presentError(_ error: Error, title: String = "Couldn't Save") {
        let alert = UIAlertController(
            title: title,
            message: error.localizedDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    override func setEditing(_ editing: Bool, animated: Bool) {
        super.setEditing(editing, animated: animated)
        updateRightBarButton()
        onEditingChanged?()
        tableView.reloadData()
    }

    private func updateRightBarButton() {
        navigationItem.rightBarButtonItem = isEditing ? editButtonItem : addBarButton
    }

    private var canArrangeTracks: Bool {
        MusicTrackSort.current.allowsManualOrder
            && trackStore.tracks.count >= 2
            && !isSearching
    }

    private func beginArrangingTracks() {
        guard canArrangeTracks else { return }
        setEditing(true, animated: true)
    }

    /// Sort choices for the Tracks heading, plus Edit Order while in Custom Order.
    /// Built on open, so the checkmark and Edit Order always match the current state.
    private func makeSortMenu() -> UIMenu {
        UIMenu(children: [
            UIDeferredMenuElement.uncached { [weak self] completion in
                completion(self?.sortMenuElements() ?? [])
            }
        ])
    }

    private func sortMenuElements() -> [UIMenuElement] {
        let current = MusicTrackSort.current
        let choices = MusicTrackSort.allCases.map { sort in
            UIAction(title: sort.title, state: sort == current ? .on : .off) { _ in
                MusicTrackSort.current = sort
            }
        }
        var elements: [UIMenuElement] = [
            UIMenu(title: "Sort By", options: .displayInline, children: choices)
        ]
        if current.allowsManualOrder {
            let edit = UIAction(
                title: "Edit Order",
                image: UIImage(systemName: "arrow.up.arrow.down"),
                attributes: canArrangeTracks ? [] : [.disabled]
            ) { [weak self] _ in
                self?.beginArrangingTracks()
            }
            elements.append(UIMenu(options: .displayInline, children: [edit]))
        }
        return elements
    }

    // MARK: - Table

    override func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override func tableView(_ tableView: UITableView,
                            numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section)! {
        case .playlists:
            return max(shownPlaylists.count, 1)
        case .tracks:
            return max(shownTracks.count, 1)
        }
    }

    override func tableView(_ tableView: UITableView,
                            viewForHeaderInSection section: Int) -> UIView? {
        guard let header = tableView.dequeueReusableHeaderFooterView(
            withIdentifier: MusicSectionHeaderView.reuseId
        ) as? MusicSectionHeaderView else { return nil }
        switch Section(rawValue: section)! {
        case .playlists:
            header.configure(title: "Playlists", sort: nil, menu: nil)
        case .tracks:
            // Sorting one song is nothing; while dragging rows the order is being set.
            let offersSort = trackStore.tracks.count >= 2 && !isEditing
            header.configure(
                title: "Tracks",
                sort: offersSort ? MusicTrackSort.current : nil,
                menu: offersSort ? makeSortMenu() : nil
            )
        }
        return header
    }

    override func tableView(_ tableView: UITableView,
                            cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: cellReuseId, for: indexPath)
        var config = cell.defaultContentConfiguration()
        cell.accessoryType = .none
        cell.accessoryView = nil
        cell.selectionStyle = .default
        cell.showsReorderControl = false

        switch Section(rawValue: indexPath.section)! {
        case .playlists:
            if shownPlaylists.isEmpty {
                config.text = isSearching ? "No matching playlists" : "No playlists yet"
                config.textProperties.color = .secondaryLabel
                cell.selectionStyle = .none
            } else {
                let playlist = shownPlaylists[indexPath.row]
                let isCurrent = player.playlistId == playlist.id
                config.text = playlist.name
                config.secondaryText = nil
                config.image = UIImage(systemName: "music.note.list")
                applyNowPlayingStyle(&config, isCurrent: isCurrent)
                if !isEditing {
                    cell.accessoryView = AudioMusicRowViews.playlistAccessory(
                        // Songs still arriving from another device are not counted.
                        songCount: playlist.trackIds.filter {
                            trackStore.track(id: $0) != nil
                        }.count
                    )
                }
            }
        case .tracks:
            if shownTracks.isEmpty {
                config.text = isSearching ? "No matching music" : "No music yet"
                config.textProperties.color = .secondaryLabel
                cell.selectionStyle = .none
            } else {
                let track = shownTracks[indexPath.row]
                let isCurrent = player.currentTrack?.id == track.id
                config.text = track.title
                // One line per song: long titles end in "…", no artist line.
                config.textProperties.numberOfLines = 1
                config.textProperties.lineBreakMode = .byTruncatingTail
                let symbol = isCurrent && player.isPlaying
                    ? "speaker.wave.2.fill" : "music.note"
                config.image = UIImage(systemName: symbol)
                applyNowPlayingStyle(&config, isCurrent: isCurrent)
                cell.showsReorderControl = isEditing
                // Song actions live on press-and-hold (context menu), not a ⋯ button.
                cell.accessoryView = AudioMusicRowViews.durationAccessory(duration: track.duration)
            }
        }

        cell.contentConfiguration = config
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !isEditing else { return }
        switch Section(rawValue: indexPath.section)! {
        case .playlists:
            guard !shownPlaylists.isEmpty else { return }
            openPlaylist(shownPlaylists[indexPath.row])
        case .tracks:
            guard !shownTracks.isEmpty else { return }
            let track = shownTracks[indexPath.row]
            if player.tapStopsPlayback(for: track.id) {
                player.stop()
            } else {
                player.playAll(startingAt: track.id)
            }
        }
    }

    override func tableView(_ tableView: UITableView,
                            canEditRowAt indexPath: IndexPath) -> Bool {
        switch Section(rawValue: indexPath.section)! {
        case .playlists:
            guard !isEditing else { return false }
            guard !shownPlaylists.isEmpty else { return false }
            return !shownPlaylists[indexPath.row].isProtected
        case .tracks:
            guard !shownTracks.isEmpty else { return false }
            return true
        }
    }

    override func tableView(
        _ tableView: UITableView,
        editingStyleForRowAt indexPath: IndexPath
    ) -> UITableViewCell.EditingStyle {
        // Arrange is reorder-only; delete stays on ⋯ / swipe.
        .none
    }

    override func tableView(
        _ tableView: UITableView,
        shouldIndentWhileEditingRowAt indexPath: IndexPath
    ) -> Bool {
        false
    }

    override func tableView(_ tableView: UITableView,
                            canMoveRowAt indexPath: IndexPath) -> Bool {
        isEditing
            && Section(rawValue: indexPath.section) == .tracks
            && canArrangeTracks
    }

    override func tableView(
        _ tableView: UITableView,
        moveRowAt sourceIndexPath: IndexPath,
        to destinationIndexPath: IndexPath
    ) {
        guard Section(rawValue: sourceIndexPath.section) == .tracks,
              Section(rawValue: destinationIndexPath.section) == .tracks
        else { return }
        var ids = trackStore.tracks.map(\.id)
        let moved = ids.remove(at: sourceIndexPath.row)
        ids.insert(moved, at: destinationIndexPath.row)
        trackStore.reorder(trackIds: ids)
    }

    override func tableView(
        _ tableView: UITableView,
        targetIndexPathForMoveFromRowAt sourceIndexPath: IndexPath,
        toProposedIndexPath proposedIndexPath: IndexPath
    ) -> IndexPath {
        guard Section(rawValue: proposedIndexPath.section) == .tracks else {
            return IndexPath(
                row: sourceIndexPath.row,
                section: Section.tracks.rawValue
            )
        }
        return proposedIndexPath
    }

    override func tableView(
        _ tableView: UITableView,
        leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        guard Section(rawValue: indexPath.section) == .tracks,
              !isEditing,
              shownTracks.indices.contains(indexPath.row)
        else { return nil }
        return AudioQueueActions.leadingSwipe(
            for: shownTracks[indexPath.row].id, host: self
        )
    }

    override func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        switch Section(rawValue: indexPath.section)! {
        case .playlists:
            guard !shownPlaylists.isEmpty else { return nil }
            let playlist = shownPlaylists[indexPath.row]
            guard !playlist.isProtected else { return nil }
            let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
                self?.confirmDeletePlaylist(playlist, completion: done)
            }
            return UISwipeActionsConfiguration(actions: [delete])
        case .tracks:
            guard !shownTracks.isEmpty else { return nil }
            let track = shownTracks[indexPath.row]
            var actions: [UIContextualAction] = []
            if !track.isProtected {
                let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
                    self?.confirmDeleteTrack(track, completion: done)
                }
                actions.append(delete)
            }
            let add = UIContextualAction(style: .normal, title: "Add to…") { [weak self] _, _, done in
                self?.promptAddToPlaylist(trackId: track.id)
                done(true)
            }
            add.backgroundColor = .accent
            actions.append(add)
            return UISwipeActionsConfiguration(actions: actions)
        }
    }

    private func confirmDeletePlaylist(
        _ playlist: AudioPlaylist,
        completion: @escaping (Bool) -> Void
    ) {
        let alert = UIAlertController(
            title: "Delete Playlist?",
            message: "“\(playlist.name)” will be removed. Tracks stay in Music.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in
            completion(false)
        })
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { _ in
            AudioPlaylistStore.shared.delete(id: playlist.id)
            completion(true)
        })
        present(alert, animated: true)
    }

    private func confirmDeleteTrack(
        _ track: AudioTrack,
        completion: @escaping (Bool) -> Void
    ) {
        let alert = UIAlertController(
            title: "Delete Track?",
            message: "“\(track.title)” will be removed from Music.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in
            completion(false)
        })
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { _ in
            AudioStore.shared.remove(id: track.id)
            completion(true)
        })
        present(alert, animated: true)
    }

    override func tableView(
        _ tableView: UITableView,
        contextMenuConfigurationForRowAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        switch Section(rawValue: indexPath.section)! {
        case .playlists:
            guard !shownPlaylists.isEmpty else { return nil }
            let playlist = shownPlaylists[indexPath.row]
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) {
                [weak self] _ in
                let open = UIAction(
                    title: "Open",
                    image: UIImage(systemName: "music.note.list")
                ) { _ in
                    self?.openPlaylist(playlist)
                }
                var children: [UIMenuElement] = [open]
                if !playlist.isProtected {
                    let rename = UIAction(
                        title: "Rename",
                        image: UIImage(systemName: "pencil")
                    ) { _ in
                        self?.promptRenamePlaylist(playlist)
                    }
                    let delete = UIAction(
                        title: "Delete",
                        image: UIImage(systemName: "trash"),
                        attributes: .destructive
                    ) { _ in
                        self?.confirmDeletePlaylist(playlist) { _ in }
                    }
                    children.append(contentsOf: [rename, delete])
                }
                return UIMenu(children: children)
            }
        case .tracks:
            guard !shownTracks.isEmpty, !isEditing else { return nil }
            let track = shownTracks[indexPath.row]
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) {
                [weak self] _ in
                self?.trackMoreMenu(for: track)
            }
        }
    }

    /// Long-press menu for a library track (Play is row tap, not listed here).
    /// Play Next / Add to Queue lead it while music is loaded. Reordering the list is
    /// not here: it acts on every song, so it is Edit Order in the Tracks Sort menu.
    private func trackMoreMenu(for track: AudioTrack) -> UIMenu {
        let add = UIAction(
            title: "Add to Playlist",
            image: UIImage(systemName: "text.badge.plus")
        ) { [weak self] _ in
            self?.promptAddToPlaylist(trackId: track.id)
        }
        var children: [UIMenuElement] = []
        if let queue = AudioQueueActions.menuSection(for: track.id, host: self) {
            children.append(queue)
        }
        children.append(add)
        if !track.isProtected {
            let rename = UIAction(
                title: "Rename",
                image: UIImage(systemName: "pencil")
            ) { [weak self] _ in
                self?.promptRenameTrack(track)
            }
            let delete = UIAction(
                title: "Delete",
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                self?.confirmDeleteTrack(track) { _ in }
            }
            children.append(contentsOf: [rename, delete])
        }
        return UIMenu(children: children)
    }

    private func promptRenameTrack(_ track: AudioTrack) {
        let alert = UIAlertController(
            title: "Rename", message: nil, preferredStyle: .alert
        )
        alert.addTextField {
            $0.text = track.title
            $0.autocapitalizationType = .words
            $0.clearButtonMode = .whileEditing
            UserDisplayName.configureTextField($0)
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self] _ in
            let name = alert.textFields?.first?.text ?? ""
            do {
                try AudioStore.shared.rename(id: track.id, to: name)
            } catch {
                self?.presentError(error, title: "Couldn't Rename")
            }
        })
        alert.preferConfirmAction()
        present(alert, animated: true)
    }

    private func promptRenamePlaylist(_ playlist: AudioPlaylist) {
        let alert = UIAlertController(
            title: "Rename Playlist", message: nil, preferredStyle: .alert
        )
        alert.addTextField {
            $0.text = playlist.name
            $0.autocapitalizationType = .words
            $0.clearButtonMode = .whileEditing
            UserDisplayName.configureTextField($0)
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self] _ in
            let name = alert.textFields?.first?.text ?? ""
            do {
                try AudioPlaylistStore.shared.rename(id: playlist.id, to: name)
            } catch {
                self?.presentError(error, title: "Couldn't Rename")
            }
        })
        alert.preferConfirmAction()
        present(alert, animated: true)
    }

    private func promptAddToPlaylist(trackId: UUID) {
        let playlists = playlistStore.playlists
        guard !playlists.isEmpty else {
            promptNewPlaylist()
            return
        }
        let sheet = UIAlertController(
            title: "Add to Playlist", message: nil, preferredStyle: .actionSheet
        )
        for playlist in playlists {
            sheet.addAction(UIAlertAction(title: playlist.name, style: .default) { _ in
                AudioPlaylistStore.shared.add(trackId: trackId, toPlaylistId: playlist.id)
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = tableView
            popover.sourceRect = CGRect(
                x: tableView.bounds.midX, y: tableView.bounds.midY, width: 1, height: 1
            )
            popover.permittedArrowDirections = []
        }
        present(sheet, animated: true)
    }

    /// Blues + semibold for the active playlist / track row.
    private func applyNowPlayingStyle(
        _ config: inout UIListContentConfiguration,
        isCurrent: Bool
    ) {
        let body = UIFont.preferredFont(forTextStyle: .body)
        if isCurrent {
            config.textProperties.color = .accent
            config.textProperties.font = .systemFont(ofSize: body.pointSize, weight: .semibold)
            config.secondaryTextProperties.color = UIColor.accent.withAlphaComponent(0.7)
            config.imageProperties.tintColor = .accent
        } else {
            config.textProperties.color = .label
            config.textProperties.font = body
            config.secondaryTextProperties.color = .secondaryLabel
            config.imageProperties.tintColor = .secondaryLabel
        }
    }
}
