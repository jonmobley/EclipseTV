//
//  ScreensConfig.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// Where Eclipse Screens lives and whether this build offers it.
///
/// Eclipse Screens (the Eclipse Box signage player) has no accounts and no live
/// copy yet: only the private test copy behind one shared passcode. So the page
/// is offered in debug and TestFlight builds only, never in an App Store build.
enum ScreensConfig {

    /// The private online test copy.
    static let defaultServerURL = URL(string: "https://screens.eclipseapp.com")!

    /// UserDefaults key that points the page at another copy. A launch argument
    /// works too: `-EclipseScreens.serverURL http://localhost:4330`.
    static let serverURLKey = "EclipseScreens.serverURL"

    /// Keychain key for the test copy's passcode.
    static let passcodeKey = "screens.passcode"

    /// Whether Settings shows Eclipse Screens in this build.
    static var isOffered: Bool {
        offers(isDebug: isDebugBuild, receiptName: Bundle.main.appStoreReceiptURL?.lastPathComponent)
    }

    /// The rule behind `isOffered`: debug builds and TestFlight builds (which
    /// carry a `sandboxReceipt`) only.
    static func offers(isDebug: Bool, receiptName: String?) -> Bool {
        isDebug || receiptName == "sandboxReceipt"
    }

    /// The copy to talk to: the override when it is a good web address, else the test copy.
    static var serverURL: URL {
        serverURL(override: UserDefaults.standard.string(forKey: serverURLKey))
    }

    static func serverURL(override: String?) -> URL {
        guard let text = override?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host != nil
        else { return defaultServerURL }
        return url
    }

    /// The passcode typed earlier on this device, if any.
    static var passcode: String? {
        get { KeychainStore.string(forKey: passcodeKey) }
        set {
            if let newValue, !newValue.isEmpty {
                KeychainStore.set(newValue, forKey: passcodeKey)
            } else {
                KeychainStore.removeValue(forKey: passcodeKey)
            }
        }
    }

    private static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}
