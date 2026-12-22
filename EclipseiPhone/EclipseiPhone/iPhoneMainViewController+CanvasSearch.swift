//
//  iPhoneMainViewController+CanvasSearch.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Whole-app search on a full iPad canvas (Home / Show / Library
//               tabs, no pager). The magnifier left of the tabs opens the field
//               in their place; results cover the page under the header. A
//               result goes where it is: a Show opens, a card filters the open
//               Show, a song filters the Music drawer (both keep the field up so
//               the filter shows), and Library opens with its own search field
//               holding the words. Cancel shows everything again. Same rules and
//               list as the iPhone's search page (`AppSearch`).
//  Thread Safety: Main thread only - UIKit.
//

import UIKit

extension iPhoneMainViewController {

    /// The magnifier was tapped on a full iPad canvas.
    func beginCanvasSearch() {
        guard headerBar.showsDestinationTabs, !headerBar.isSearching else { return }
        searchingTab = nil
        headerBar.beginSearch(placeholder: "Search Eclipse")
        showCanvasSearchResults()
    }

    /// Puts the results layer up (once built) and fills it for the typed text.
    func showCanvasSearchResults() {
        let results = canvasSearchResultsView
        if results.superview == nil {
            results.translatesAutoresizingMaskIntoConstraints = false
            results.onSelect = { [weak self] result in
                self?.selectAppSearchResult(result)
            }
            view.addSubview(results)
            NSLayoutConstraint.activate([
                results.topAnchor.constraint(equalTo: headerBar.bottomAnchor),
                results.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                results.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                results.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
        }
        results.isHidden = false
        view.bringSubviewToFront(results)
        view.bringSubviewToFront(headerBar)
        // VoiceOver reads only the field and the list, not the page beneath.
        if canvasSearchCoveredViews.isEmpty {
            canvasSearchCoveredViews = view.subviews.filter {
                $0 !== results && $0 !== headerBar && !$0.accessibilityElementsHidden
            }
            canvasSearchCoveredViews.forEach { $0.accessibilityElementsHidden = true }
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
        }
        refreshAppSearchResults()
    }

    func hideCanvasSearchResults() {
        canvasSearchResultsView.isHidden = true
        canvasSearchResultsView.showPrompt()
        canvasSearchCoveredViews.forEach { $0.accessibilityElementsHidden = false }
        canvasSearchCoveredViews = []
    }

    func selectCanvasSearchResult(_ result: AppSearchResult) {
        let query = headerBar.searchText
        switch result.target {
        case .show(let id):
            endPageSearch(returnsToPage: false)
            libraryViewController.openLocalAlbum(id: id)
        case .page(.library):
            // The Library page covers the header, so it carries the words in
            // its own search field instead.
            endPageSearch(returnsToPage: false)
            presentMediaLibrary()
            mediaLibraryPageInFront?.showSearch(query)
        case .page(let tab):
            searchingTab = tab
            searchedShowId = libraryViewController.openShowId
            switch tab {
            case .show:
                libraryViewController.setShowSearchQuery(query)
            case .music:
                audioLibraryNavController?.popToRootViewController(animated: false)
                audioLibraryViewController.searchQuery = query
                if isMusicInDrawer, musicDrawer.progress < 0.5 {
                    toggleMusicDrawer()
                }
            case .home, .library:
                break
            }
            hideCanvasSearchResults()
            headerBar.dismissSearchKeyboard()
        }
    }

    /// The pushed (or presented) Library page, once `presentMediaLibrary` shows it.
    private var mediaLibraryPageInFront: MediaLibraryPickerViewController? {
        if let picker = navigationController?.topViewController
            as? MediaLibraryPickerViewController {
            return picker
        }
        let presented = presentationAnchor.presentedViewController as? UINavigationController
        return presented?.topViewController as? MediaLibraryPickerViewController
    }
}
