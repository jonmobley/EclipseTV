//
//  iPhoneMainViewController+AppSearch.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Search is a page of its own, one swipe left of Home; the icon
//               beside the tabs goes there from any page. It looks through the
//               whole app (Shows, the open Show's cards, Library, Music) and lists
//               what it finds. Tapping a Show opens it; tapping anything else goes
//               to its page with the search applied there, so the match is on
//               screen. Typing again returns to the search page and its list.
//               Cancel goes back to the page search was opened from; a swipe
//               back lands on Home. See `AppSearch`.
//  Thread Safety: Main thread only - UIKit.
//

import UIKit

extension iPhoneMainViewController {

    /// Puts the results list in the pager as its first page, ahead of Home, so
    /// it swipes like the others. It starts below the header (as Library does)
    /// and runs to the bottom edge; its rows stop at the keyboard.
    func setupAppSearchResults() {
        let results = appSearchResultsView
        results.translatesAutoresizingMaskIntoConstraints = false
        results.isHidden = !isHomeTabPaging
        results.showPrompt()
        results.onSelect = { [weak self] result in
            self?.selectAppSearchResult(result)
        }
        homePagerScrollView.addSubview(results)
        let content = homePagerScrollView.contentLayoutGuide
        let width = results.widthAnchor.constraint(
            equalToConstant: libraryPageWidthConstraint?.constant ?? 320
        )
        let top = results.topAnchor.constraint(
            equalTo: content.topAnchor,
            constant: libraryPageTopConstraint?.constant ?? 0
        )
        searchPageWidthConstraint = width
        searchPageTopConstraint = top
        NSLayoutConstraint.activate([
            results.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            width, top,
            results.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
    }

    /// The search icon was tapped: goes to the search page and opens its field,
    /// whichever page is in front.
    func beginPageSearch() {
        guard isHomeTabPaging else {
            beginCanvasSearch()
            return
        }
        guard !headerBar.isSearching else { return }
        finishHomePagerSlide()
        showSearchPage(animated: true)
        openSearchFieldIfNeeded()
    }

    /// Opens the header's search field (the search page has come to the front).
    func openSearchFieldIfNeeded() {
        guard isHomeTabPaging, !headerBar.isSearching else { return }
        searchingTab = nil
        // The field takes the tab row's place, so the header keeps its height.
        headerBar.beginSearch(placeholder: "Search Eclipse")
        refreshAppSearchResults()
    }

    /// The search text changed: back to the whole-app list for the new text.
    func applyPageSearch(_ text: String) {
        if searchingTab != nil {
            searchingTab = nil
            clearPageSearchFilters()
        }
        if !isHomeTabPaging {
            showCanvasSearchResults()
        } else if !isSearchPageInFront {
            // Typed on a page a result was filtering: the list is on the search page.
            finishHomePagerSlide()
            showSearchPage(animated: true)
        }
        refreshAppSearchResults()
    }

    /// Closes the search field and shows every page whole again.
    ///
    /// Also runs when the page changes or the Show does: a filter left on a page
    /// nobody is looking at would hide cards with nothing on screen to say why.
    ///
    /// - Parameter returnsToPage: From the search page, go back to the page search
    ///   was opened from. Pass `false` when the caller is about to go elsewhere.
    func endPageSearch(animated: Bool = true, returnsToPage: Bool = true) {
        guard searchingTab != nil || headerBar.isSearching || isSearchPageInFront
        else { return }
        searchingTab = nil
        clearPageSearchFilters()
        headerBar.endSearch()
        appSearchResultsView.showPrompt()
        hideCanvasSearchResults()
        guard isSearchPageInFront else { return }
        if !isHomeTabPaging {
            isSearchPageInFront = false
        } else if returnsToPage {
            setHomeTab(homeTab, animated: animated)
        }
    }

    // MARK: - Private

    private func clearPageSearchFilters() {
        libraryPagePicker?.setHomeTabSearchQuery("")
        libraryViewController.setShowSearchQuery("")
        audioLibraryViewController.searchQuery = ""
    }

    /// Lists what matches the typed text; nothing typed says what search covers.
    func refreshAppSearchResults() {
        let results = isHomeTabPaging ? appSearchResultsView : canvasSearchResultsView
        let query = headerBar.searchText
        let hasQuery = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard headerBar.isSearching, searchingTab == nil, hasQuery else {
            results.showPrompt()
            return
        }
        let catalog = appSearchCatalog()
        results.thisShowName = catalog.thisShowName
        results.show(AppSearch.results(for: query, in: catalog.catalog), query: query)
    }

    func selectAppSearchResult(_ result: AppSearchResult) {
        guard isHomeTabPaging else {
            selectCanvasSearchResult(result)
            return
        }
        switch result.target {
        case .show(let id):
            endPageSearch(returnsToPage: false)
            libraryViewController.openLocalAlbum(id: id)
            setHomeTab(.show, animated: true)
        case .page(let tab):
            let query = headerBar.searchText
            // The filtered list is each page's first screen; a playlist, album or
            // preview left open there would hide the match.
            switch tab {
            case .music: audioLibraryNavController?.popToRootViewController(animated: false)
            case .library: libraryPageNavController?.popToRootViewController(animated: false)
            case .home, .show: break
            }
            searchingTab = tab
            searchedShowId = libraryViewController.openShowId
            switch tab {
            case .library: libraryPagePicker?.setHomeTabSearchQuery(query)
            case .show: libraryViewController.setShowSearchQuery(query)
            case .music: audioLibraryViewController.searchQuery = query
            case .home: break
            }
            headerBar.dismissSearchKeyboard()
            setHomeTab(tab, animated: true)
        }
    }

    /// Everything search can find right now.
    private func appSearchCatalog() -> (catalog: AppSearchCatalog, thisShowName: String?) {
        var catalog = AppSearchCatalog()
        catalog.shows = LocalAlbumStore.shared.albums.map { show in
            (id: show.id, entry: AppSearchEntry(title: show.name, symbolName: show.showPickerIconName))
        }

        var thisShowName: String?
        if let showId = libraryViewController.openShowId {
            thisShowName = LocalAlbumStore.shared.album(id: showId)?.name
            catalog.thisShow = libraryViewController.openShowGridItems.compactMap(Self.searchEntry)
        }

        let hidden = PendingDeletes.shared.hiddenLibraryIds
        let media = TVLibraryStore.shared.items.filter { !hidden.contains($0.id) }
        let pdfs = PDFStore.shared.documents.filter { !hidden.contains($0.id.uuidString) }
        catalog.library = media.map { item in
            AppSearchEntry(
                title: MediaTitleStore.displayTitle(for: item),
                keywords: [item.name],
                symbolName: ThumbnailTypeIcon.media(isVideo: item.isVideo).systemName
            )
        } + pdfs.map { pdf in
            AppSearchEntry(title: pdf.title, symbolName: ThumbnailTypeIcon.pdf.systemName)
        }

        catalog.music = AudioPlaylistStore.shared.playlists.map {
            AppSearchEntry(title: $0.name, symbolName: "music.note.list")
        } + AudioStore.shared.tracks.map {
            AppSearchEntry(title: $0.title, symbolName: "music.note")
        }
        return (catalog, thisShowName)
    }

    /// How an open Show's card is listed; found by the same words as the Show's
    /// own search (`ShowGridItem.searchTitle`, a preset's frame name).
    private static func searchEntry(for item: ShowGridItem) -> AppSearchEntry? {
        switch item {
        case .website(let page):
            let host = page.url.host ?? page.url.absoluteString
            return AppSearchEntry(
                title: page.title.isEmpty ? host : page.title,
                keywords: [host],
                symbolName: item.searchSymbolName
            )
        case .cameraPreset(let frameId):
            return AppSearchEntry(
                title: CameraFrameStore.shared.displayName(for: frameId),
                keywords: ["Camera Preset"],
                symbolName: item.searchSymbolName
            )
        default:
            guard let title = item.searchTitle else { return nil }
            return AppSearchEntry(
                title: title, keywords: item.searchKeywords, symbolName: item.searchSymbolName
            )
        }
    }
}
