//
//  CameraLiveViewController+Frame.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Camera Frame Overlay + Header Add

extension CameraLiveViewController {

    /// Adds the PNG frame overlay on the phone panel.
    func setupFrameOverlay() {
        frameOverlayView.contentMode = .scaleAspectFit
        frameOverlayView.clipsToBounds = true
        frameOverlayView.isUserInteractionEnabled = false
        frameOverlayView.translatesAutoresizingMaskIntoConstraints = true
        panelView.addSubview(frameOverlayView)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(cameraFrameStoreChanged),
            name: CameraFrameStore.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(cameraKitStoreChanged),
            name: CameraKitStore.didChangeNotification,
            object: nil
        )
        refreshFrameOverlay()
    }

    /// Keeps the PNG overlay matched to the phone camera panel.
    func layoutFrameOverlay() {
        frameOverlayView.frame = previewView.frame
        frameOverlayView.transform = previewView.transform
        panelView.bringSubviewToFront(frameOverlayView)
    }

    /// Reloads the selected frame image onto the phone overlay.
    func refreshFrameOverlay() {
        frameOverlayView.image = CameraKitStore.shared.activeFrameImage
        frameOverlayView.isHidden = frameOverlayView.image == nil
        layoutFrameOverlay()
    }

    @objc func cameraFrameStoreChanged() {
        refreshFrameOverlay()
        reloadFrameRibbon()
        refreshSavePresetButton()
    }

    // MARK: Header +

    /// Adds the header + (called from `viewDidLoad`).
    func setupAddButton() {
        var config = UIButton.Configuration.plain()
        let symbol = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        config.image = UIImage(systemName: "plus", withConfiguration: symbol)
        config.baseForegroundColor = .white
        config.background.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        addButton.configuration = config
        addButton.accessibilityLabel = "Add Frame or Picture"
        addButton.translatesAutoresizingMaskIntoConstraints = true
        addButton.showsMenuAsPrimaryAction = true
        // Built as it opens: what can be added changes (room left, Camera Mode).
        addButton.menu = UIMenu(children: [
            UIDeferredMenuElement.uncached { [weak self] completion in
                completion(self?.headerAddMenuItems() ?? [])
            }
        ])
        view.addSubview(addButton)
    }

    /// The add choices, then All Pictures (hide, rename, rotate, delete).
    func headerAddMenuItems() -> [UIMenuElement] {
        let adds: [UIMenuElement] = (pictureAddMenu()?.children ?? []).compactMap { element in
            guard let action = element as? UIAction else { return nil }
            return UIAction(title: action.title, image: action.image) { [weak self] _ in
                self?.afterFinishingMovie { action.performWithSender(nil, target: nil) }
            }
        }
        let all = UIAction(
            title: "All Pictures…", image: UIImage(systemName: "photo.on.rectangle.angled")
        ) { [weak self] _ in
            self?.afterFinishingMovie { self?.presentPicturesSheet() }
        }
        guard !adds.isEmpty else { return [all] }
        let title = pictureAddMenu()?.title ?? ""
        return [
            UIMenu(title: title, options: .displayInline, children: adds),
            UIMenu(options: .displayInline, children: [all])
        ]
    }

    /// A sheet over the camera hides the record control, so a movie is saved first.
    private func afterFinishingMovie(_ work: @escaping () -> Void) {
        guard CameraManager.shared.isRecording else { return work() }
        finalizeRecordingIfNeeded(completion: work)
    }
}
