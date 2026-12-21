//
//  PlaylistSongPickerViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// What a tap on a song does in the "Add Songs" list of a playlist.
enum PlaylistSongPickRule {
    enum Change: Equatable {
        case add
        case remove
        /// A built-in song stays in its built-in playlist.
        case none
    }

    static func change(
        isMember: Bool, playlistIsProtected: Bool, trackIsProtected: Bool
    ) -> Change {
        guard isMember else { return .add }
        return playlistIsProtected && trackIsProtected ? .none : .remove
    }
}

/// "Add Songs": every song in Music, ticked when it is in the playlist. A tap
/// adds or takes out the song at once; Done closes the sheet.
final class PlaylistSongPickerViewController: UITableViewController {

    private let playlistId: UUID
    private let cellReuseId = "songPickCell"

    private var playlist: AudioPlaylist? {
        AudioPlaylistStore.shared.playlist(id: playlistId)
    }

    private var tracks: [AudioTrack] { AudioStore.shared.tracks }

    init(playlistId: UUID) {
        self.playlistId = playlistId
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Add Songs"
        tableView.accessibilityIdentifier = "playlist.songPicker"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: cellReuseId)
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .done,
            primaryAction: UIAction { [weak self] _ in
                self?.dismiss(animated: true)
            }
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(reload),
            name: AudioPlaylistStore.didChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(reload),
            name: AudioStore.didChangeNotification, object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func reload() {
        guard playlist != nil else {
            dismiss(animated: true)
            return
        }
        tableView.reloadData()
    }

    override func tableView(
        _ tableView: UITableView, numberOfRowsInSection section: Int
    ) -> Int {
        max(tracks.count, 1)
    }

    override func tableView(
        _ tableView: UITableView, titleForFooterInSection section: Int
    ) -> String? {
        tracks.isEmpty ? nil : "Tap a song to add it. Tap again to take it out."
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: cellReuseId, for: indexPath)
        var config = cell.defaultContentConfiguration()
        cell.accessoryType = .none
        cell.accessibilityTraits = .button
        guard tracks.indices.contains(indexPath.row) else {
            config.text = "No songs yet"
            config.secondaryText = "Add music on the Music page first"
            config.textProperties.color = .secondaryLabel
            cell.selectionStyle = .none
            cell.contentConfiguration = config
            return cell
        }
        let track = tracks[indexPath.row]
        let isMember = playlist?.trackIds.contains(track.id) ?? false
        config.text = track.title
        config.textProperties.numberOfLines = 1
        config.textProperties.lineBreakMode = .byTruncatingTail
        config.secondaryText = AudioMusicRowViews.formatDuration(track.duration)
        config.secondaryTextProperties.color = .secondaryLabel
        config.image = UIImage(systemName: "music.note")
        config.imageProperties.tintColor = .secondaryLabel
        cell.contentConfiguration = config
        cell.accessoryType = isMember ? .checkmark : .none
        cell.selectionStyle = .default
        if isMember { cell.accessibilityTraits.insert(.selected) }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard tracks.indices.contains(indexPath.row), let playlist else { return }
        let track = tracks[indexPath.row]
        let change = PlaylistSongPickRule.change(
            isMember: playlist.trackIds.contains(track.id),
            playlistIsProtected: playlist.isProtected,
            trackIsProtected: track.isProtected
        )
        switch change {
        case .add:
            AudioPlaylistStore.shared.add(trackId: track.id, toPlaylistId: playlistId)
        case .remove:
            AudioPlaylistStore.shared.remove(trackId: track.id, fromPlaylistId: playlistId)
        case .none:
            break
        }
    }
}
