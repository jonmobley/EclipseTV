//
//  TVConnectLinkTests.swift
//  EclipseiPhoneTests
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  The Apple TV's QR code carries its pairing code and name after the "#" of the
//  moxieapps.io page address. Scanning it opens the iPhone app, which reads them
//  here and connects to that TV with no typing.
//

import Testing
import Foundation
@testable import EclipseiPhone

struct TVConnectLinkTests {

    /// Exactly what the Apple TV puts in its QR code (`EmptyStateView.connectURL`).
    private func tvQR(code: String, name: String) -> URL {
        let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let encode = { (value: String) in value.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }
        return URL(string: "https://moxieapps.io/eclipse/iphone#c=\(encode(code))&tv=\(encode(name))")!
    }

    @Test func readsTheTVsQRCode() {
        let link = TVConnectLink(url: tvQR(code: "123456", name: "Living Room"))
        #expect(link?.code == "123456")
        #expect(link?.tvName == "Living Room")
    }

    @Test func namesWithSymbolsAndAccentsReadBackWhole() {
        for name in ["Den & Kitchen", "Room 1+2", "a=b", "Salón #2", "Jon’s Apple TV", "教室"] {
            #expect(TVConnectLink(url: tvQR(code: "654321", name: name))?.tvName == name, "\(name)")
        }
    }

    @Test func theAppLinkWorksToo() {
        let link = TVConnectLink(url: URL(string: "eclipse://tv?c=123%20456&tv=Lobby")!)
        #expect(link == TVConnectLink(code: "123456", tvName: "Lobby"))
    }

    @Test func aLinkWithNoNameStillConnects() {
        let link = TVConnectLink(url: URL(string: "https://www.moxieapps.io/eclipse/iphone/#c=111222")!)
        #expect(link?.code == "111222")
        #expect(link?.tvName == nil)
    }

    @Test func refusesLinksThatAreNotATVsCode() {
        let refused = [
            "https://moxieapps.io/eclipse/iphone",                 // older Apple TV builds: just the page
            "https://moxieapps.io/eclipse/iphone#c=12345",         // too short
            "https://moxieapps.io/eclipse/iphone#c=abcdef",
            "https://moxieapps.io/eclipse/iphone?c=123456",        // code must not be sent to the server
            "https://moxieapps.io/eclipse/mac#c=123456",
            "https://example.com/eclipse/iphone#c=123456",
            "http://moxieapps.io/eclipse/iphone#c=123456",
            "eclipse://mac-remote?h=192.168.1.10&p=7878#t=abc",   // the Mac remote's own link
            "eclipse://phone-camera?c=123456",
        ]
        for raw in refused {
            #expect(TVConnectLink(url: URL(string: raw)!) == nil, "\(raw) should be refused")
        }
    }

    @Test func builtLinkReadsBack() {
        let link = TVConnectLink(code: "987 654", tvName: "  Gym & Stage  ")!
        #expect(link.tvName == "Gym & Stage")
        #expect(link.url.flatMap(TVConnectLink.init(url:)) == link)
        #expect(link.url == tvQR(code: "987654", name: "Gym & Stage"))
    }
}
