//
//  PresentationViewController+Web.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit
import WebKit

// MARK: - Web Presentation

extension PresentationViewController: WKNavigationDelegate {

    /// Lazily creates and returns the external-display web view.
    func ensureWebView() -> WKWebView {
        if let webView = webView { return webView }

        // Same persistent store + process pool as the phone browser.
        let view = WKWebView(
            frame: .zero,
            configuration: EclipseWebKit.makeConfiguration()
        )
        EclipseWebKit.applyDesktopSite(to: view)
        view.navigationDelegate = self
        view.scrollView.showsVerticalScrollIndicator = false
        view.scrollView.showsHorizontalScrollIndicator = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = false
        // Start black; `webBackgroundTint` replaces this once the page reports a colour.
        view.backgroundColor = WebBackgroundTint.fallback
        view.scrollView.backgroundColor = WebBackgroundTint.fallback
        // Non-interactive on the TV; the phone preview drives scrolling/navigation.
        view.isUserInteractionEnabled = false

        webContainer.addSubview(view)
        webView = view
        webBackgroundTint = WebBackgroundTint(webView: view)
        return view
    }

    /// Shows `url` on the external web view and applies Vertical/scale layout.
    ///
    /// Called from the transition commit, so the page that just painted on the
    /// overlay is adopted as primary rather than loaded a second time.
    func showWeb(url: URL) {
        hideCamera()
        hidePDF()
        hideMediaContainer()
        messageLabel.text = nil
        imageView.isHidden = true
        imageView.image = nil
        activityIndicator.stopAnimating()

        // Embed shell has a different message handler — rebuild for bookmarks.
        if webVideoLink != nil {
            teardownWebKeepingContainerVisible()
        }

        parkedWebTeardown?.cancel()
        parkedWebTeardown = nil
        webContainer.isHidden = false
        adoptIncomingWebView(loadedWith: url)
        let view = ensureWebView()
        applyWebLayout()

        if webRequestedURL != url {
            webRequestedURL = url
            view.load(URLRequest(url: url))
        }
    }

    /// Promotes the overlay's web view to primary, replacing any older primary.
    ///
    /// The overlay view already holds the rendered page. Reloading it into a
    /// separate primary view showed a blank primary the moment the overlay was
    /// dropped, and paid the network twice.
    /// - Parameter url: What the overlay view was asked to load.
    func adoptIncomingWebView(loadedWith url: URL) {
        guard let incoming = incomingWebView else { return }
        incomingWebView = nil
        incomingWebVideoLink = nil
        incomingWebNavigation = nil
        if let old = webView, old !== incoming {
            old.stopLoading()
            old.navigationDelegate = nil
            old.removeFromSuperview()
        }
        incoming.navigationDelegate = self
        if incoming.superview !== webContainer {
            incoming.removeFromSuperview()
            webContainer.addSubview(incoming)
        }
        if webView !== incoming {
            webView = incoming
            webRequestedURL = url
            webBackgroundTint = WebBackgroundTint(webView: incoming)
        }
    }

    /// Returns the overlay web view to wherever it belongs when a transition is
    /// cancelled or finished without a web commit.
    ///
    /// A borrowed primary (see `installIncomingWeb`) goes back to `webContainer`
    /// still loaded; a throwaway overlay view is destroyed.
    func discardIncomingWebView() {
        guard let incoming = incomingWebView else { return }
        incomingWebView = nil
        incomingWebVideoLink = nil
        incomingWebNavigation = nil
        if incoming === webView {
            incoming.removeFromSuperview()
            webContainer.addSubview(incoming)
            return
        }
        incoming.stopLoading()
        incoming.navigationDelegate = nil
        incoming.removeFromSuperview()
    }

    /// Hides the web view without destroying it (keeps process warm for reconnect).
    func hideWeb() {
        webContainer.isHidden = true
        webView?.transform = .identity
        webView?.bounds = .zero
    }

    /// How long a website the output left stays loaded for a return.
    static let parkedWebLifetime: TimeInterval = 180

    /// The output left a website: hide its page (media paused) instead of
    /// destroying it, so going back to the same site is instant and keeps its
    /// place. Dropped after `parkedWebLifetime`, under memory pressure, or when
    /// another site replaces it.
    func parkWebForReturn() {
        guard webVideoLink == nil, let parked = webView else {
            teardownWeb()
            return
        }
        parked.pauseAllMediaPlayback(completionHandler: nil)
        hideWeb()
        switch presentedSource?.content {
        case .web:
            presentedSource = nil
        default:
            break
        }
        parkedWebTeardown?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.webView === parked, self.webContainer.isHidden,
                  self.incomingWebView !== parked
            else { return }
            self.teardownWeb()
        }
        parkedWebTeardown = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.parkedWebLifetime, execute: work)
    }

    /// Memory pressure: a parked website is the first thing to go.
    func dropParkedWebIfHidden() {
        guard webView != nil, webContainer.isHidden, incomingWebView == nil else { return }
        teardownWeb()
    }

    /// Tears down the web view entirely (Stop / clear).
    func teardownWeb() {
        parkedWebTeardown?.cancel()
        parkedWebTeardown = nil
        webView?.stopLoading()
        webView?.loadHTMLString("", baseURL: nil)
        webView?.removeFromSuperview()
        webView = nil
        webRequestedURL = nil
        webBackgroundTint = nil
        teardownWebVideo()
        webContainer.isHidden = true
        switch presentedSource?.content {
        case .web, .webVideo:
            presentedSource = nil
        default:
            break
        }
    }

    /// Drops the current web view without hiding the container (rebuild mid-show).
    func teardownWebKeepingContainerVisible() {
        webView?.stopLoading()
        webView?.loadHTMLString("", baseURL: nil)
        webView?.removeFromSuperview()
        webView = nil
        webRequestedURL = nil
        webBackgroundTint = nil
        teardownWebVideo()
    }

    /// Applies present-embed or desktop scale-up + portrait rotation.
    func applyWebLayout() {
        guard !webContainer.isHidden, let webView = webView else { return }
        Self.applyWebLayout(
            to: webView,
            in: webContainer,
            pageURL: webView.url,
            isWebVideoShell: webVideoLink != nil
        )
    }

    /// Loads `url` into the live web view without tearing down the overlay.
    ///
    /// While the page is still arriving through a transition, the navigation is folded
    /// into that transition (rebuilt on `url`) so the commit installs the page the phone
    /// is actually on. The phone's warm page is interactive long before the TV has
    /// painted the bookmark, so tapping a link in that window is common. Adopting the
    /// half-loaded incoming view here instead labelled it with `url` without loading it,
    /// and the pending commit then reloaded the bookmark over it — the TV stayed on the
    /// entry page while the phone had moved on.
    func loadWeb(url: URL) {
        let source = PresentationSource.web(url)
        if isTransitionInFlight, case .web = pendingTransitionSource?.content {
            show(source)
            return
        }
        guard !webContainer.isHidden else {
            show(source)
            return
        }
        let view = ensureWebView()
        if webRequestedURL != url {
            webRequestedURL = url
            view.load(URLRequest(url: url))
        }
    }

    /// Shows the same part of the page as the phone browser: its zoom, then its
    /// position across and down. The phone never sends a zoom below fit, and this
    /// never goes below the page's own smallest zoom, so the page fills the width.
    func setWebViewport(_ viewport: WebViewportMirror) {
        guard let webView = webView, !webContainer.isHidden else { return }
        viewport.apply(to: webView.scrollView)
    }

    /// Reloads the current page.
    func reloadWeb() {
        webView?.reload()
    }

    /// Scrolls the page to the top.
    func scrollWebToTop() {
        guard let webView = webView else { return }
        webView.scrollView.setContentOffset(.zero, animated: false)
        webView.evaluateJavaScript("window.scrollTo(0, 0);", completionHandler: nil)
    }

    /// Moves a scrolling panel inside the page to match the phone.
    func applyWebScrollSync(_ event: EclipseWebScrollSync.Event) {
        guard let webView, !webContainer.isHidden,
              let js = EclipseWebScrollSync.applyJavaScript(for: event) else { return }
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Applies a phone HTML5 media event to the external WebView (play/pause/seek).
    func applyWebMediaSync(_ event: EclipseWebMediaSync.Event) {
        guard let webView, !webContainer.isHidden else { return }
        if event.action == "play"
            || (event.action == "timeupdate" && !event.paused)
            || (event.action == "seeked" && !event.paused) {
            configureAudioSession(muted: event.muted)
        }
        guard let data = try? JSONEncoder().encode(event),
              let json = String(data: data, encoding: .utf8) else { return }
        let js = EclipseWebMediaSync.applyJavaScript(jsonPayload: json)
        webView.evaluateJavaScript(js, completionHandler: nil)
    }
}
