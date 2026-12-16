//
//  ImageViewController+Pairing.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Pairing PIN presentation

extension ImageViewController {

    /// Shows the pairing code full screen, large enough to read from across a room.
    func presentPairingCode() {
        let codeScreen = PairingCodeViewController(
            currentPIN: { [weak self] in
                self?.connectionManager?.currentPairingPIN ?? PairedPeerStore.shared.currentPIN
            },
            rotatePIN: { [weak self] in
                let newPIN = self?.connectionManager?.rotatePairingPIN()
                    ?? PairedPeerStore.shared.rotatePIN()
                self?.emptyStateView.setPairingCode(newPIN)
                self?.refreshPairingHint()
                return newPIN
            }
        )
        present(codeScreen, animated: true)
    }

    /// Shows the "Link your iPhone" hint under the grid until a phone has paired.
    func refreshPairingHint() {
        pairingHintView.update(
            pin: connectionManager?.currentPairingPIN ?? PairedPeerStore.shared.currentPIN,
            hasPairedPhone: !PairedPeerStore.shared.allPairedNames().isEmpty
        )
    }

    /// Keeps the on-screen code current when it changes after a pair or too many wrong tries.
    func observePairingPIN() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePairingPINChanged),
            name: .pairingPINDidChange,
            object: nil
        )
    }

    @objc private func handlePairingPINChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Also fires when a phone pairs or every phone is forgotten.
            self.refreshPairingHint()
            guard let pin = self.connectionManager?.currentPairingPIN else { return }
            self.emptyStateView.setPairingCode(pin)
        }
    }

    /// Asks before forgetting every paired iPhone.
    func confirmForgetPairedPhones() {
        let count = connectionManager?.pairedPhoneNames.count ?? 0
        let alert = UIAlertController(
            title: "Forget Paired iPhones?",
            message: count == 0
                ? "No iPhones are paired with this Apple TV."
                : "Every iPhone will need to enter the code on this screen to connect again.",
            preferredStyle: .alert
        )
        if count > 0 {
            alert.addAction(UIAlertAction(title: "Forget", style: .destructive) { [weak self] _ in
                self?.connectionManager?.forgetAllPairedPhones()
                self?.toastView.show(message: "Paired iPhones forgotten")
            })
        }
        alert.addAction(UIAlertAction(title: count == 0 ? "OK" : "Cancel", style: .cancel))
        present(alert, animated: true)
    }
}
