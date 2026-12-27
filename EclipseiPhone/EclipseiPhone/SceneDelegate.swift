//
//  SceneDelegate.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import CloudKit
import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        // One main window only (see `SingleMainWindow`): a second one is closed and the
        // first brought forward, carrying any link the new window was opened with.
        let others = SingleMainWindow.otherMainScenes(than: scene)
        if SingleMainWindow.shouldRefuse(newRole: session.role, otherMainWindowCount: others.count),
           let existing = others.first {
            if let url = connectionOptions.urlContexts.first?.url
                ?? connectionOptions.userActivities.first(where: { $0.activityType == NSUserActivityTypeBrowsingWeb })?.webpageURL {
                (existing.delegate as? SceneDelegate)?.handleIncomingURL(url)
            }
            SingleMainWindow.refuse(session, bringingForward: existing)
            return
        }
        SingleMainWindow.applySizeRestrictions(to: windowScene)

        // Library / AirPlay chrome start in Landscape; Vertical is opt-in via Settings.
        ExternalOutputSettings.applyLaunchDefault()
        ExternalOutputSettings.restoreLandscapeIfNoVerticalShows(
            LocalAlbumStore.shared.albums
        )
        
        window = UIWindow(windowScene: windowScene)
        
        // Set main view controller
        let mainViewController = iPhoneMainViewController()
        window?.rootViewController = UINavigationController(rootViewController: mainViewController)
        window?.makeKeyAndVisible()

        // iOS 27+: AirPlay / HDMI shows the app's picture only once this is
        // registered. No-op on iOS 18–26.
        ExternalDisplaySceneAccessory.register(in: windowScene)

        // Dark appearance is declared via UIUserInterfaceStyle in Info.plist.

        // Bridge the static launch storyboard into the live UI with a short fade.
        if let window {
            LaunchSplashView.present(over: window)
        }

        // Begin watching for an AirPlay-mirrored Apple TV (external display) so the
        // selected item can be presented fullscreen on it.
        ExternalDisplayManager.shared.start()
        ShowLiveSession.shared.prepare()

        // Cold-start from an `eclipse://mac-remote` QR scan, or an Apple TV's QR code
        // (a moxieapps.io link that opens the app).
        if let url = connectionOptions.urlContexts.first?.url
            ?? connectionOptions.userActivities.first(where: { $0.activityType == NSUserActivityTypeBrowsingWeb })?.webpageURL {
            handleIncomingURL(url)
        } else {
            // Taken now, before anything on the way up can write over it.
            let resume = NSClassFromString("XCTestCase") == nil ? LiveResumeStore().take() : nil
            DispatchQueue.main.async {
                // A volunteer who never left Camera Mode lands straight back in it.
                if CameraOperatorMode.shared.isActive {
                    mainViewController.restoreCameraModeIfNeeded()
                } else if let resume {
                    mainViewController.restoreLiveResumeState(resume)
                }
            }
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        handleIncomingURL(url)
    }

    // MARK: - Deep Links

    /// An Apple TV's QR code scanned while the app is running (a moxieapps.io link).
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb, let url = userActivity.webpageURL else { return }
        handleIncomingURL(url)
    }

    /// Opens Eclipse for Mac remote or Phone Camera when Camera hands us a QR URL.
    private func handleIncomingURL(_ url: URL) {
        // An Apple TV's QR code: connect to that TV with the code it carries.
        if let link = TVConnectLink(url: url) {
            DispatchQueue.main.async {
                iPhoneMainViewController.current?.confirmTVLink(link)
            }
            return
        }
        // A queso.live presenter link: that poll's editor, or a running poll's controls.
        if let link = QuesoLink(url: url) {
            DispatchQueue.main.async {
                // A camera volunteer's phone stays on the camera.
                guard !CameraOperatorMode.shared.isActive else { return }
                iPhoneMainViewController.current?.libraryViewController.openQuesoLink(link)
            }
            return
        }
        let scheme = url.scheme?.lowercased()
        let host = url.host?.lowercased()
        guard scheme == ConnectURLParser.appScheme || scheme == "eclipse" else {
            return
        }
        // Defer until after splash / first layout so presentation has a host VC.
        DispatchQueue.main.async {
            if host == "phone-camera" {
                // Opened from outside the app: ask before sending the camera.
                iPhoneMainViewController.current?.confirmCameraModeLink(url.absoluteString)
            } else if host == ConnectURLParser.appHost {
                MacRemoteLauncher.open(connectString: url.absoluteString)
            }
        }
    }

    // Note: app lifecycle work (reconnecting, pausing auto-connect timers) is handled via
    // UIApplication notifications in `iPhoneMainViewController+Setup.swift`, so the empty
    // UISceneSession lifecycle placeholders are intentionally omitted here.

    /// Accepts a Show shared via CloudKit (`CKShare` link).
    func windowScene(
        _ windowScene: UIWindowScene,
        userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
    ) {
        guard let container = CloudKitAvailability.container() else { return }
        let op = CKAcceptSharesOperation(shareMetadatas: [cloudKitShareMetadata])
        op.acceptSharesResultBlock = { result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    // Ask the shared engine for the new zone directly. Posting a
                    // store notification instead only made the private engine
                    // re-save every Show the user already owned.
                    EclipseSyncController.shared.fetchAcceptedShares()
                case .failure(let error):
                    let alert = UIAlertController(
                        title: "Unable to Accept Share",
                        message: error.localizedDescription,
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    self.window?.rootViewController?.present(alert, animated: true)
                }
            }
        }
        container.add(op)
    }
}
