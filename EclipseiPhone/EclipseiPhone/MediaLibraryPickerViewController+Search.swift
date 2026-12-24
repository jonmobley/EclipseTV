//
//  MediaLibraryPickerViewController+Search.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

// MARK: - Title Search

extension MediaLibraryPickerViewController: UISearchResultsUpdating, UISearchControllerDelegate {

    /// Magnifying glass stays trailing; Add stays further trailing in Show mode.
    func updateRightBarButtons(searchActive: Bool) {
        // Selecting: just Done and Actions. The Home header draws them on its page.
        if isSelecting, !isHomeTabPage {
            navigationItem.rightBarButtonItems = selectionBarButtons
            return
        }
        var items: [UIBarButtonItem] = []
        if let addButton, isAddToShowMode {
            items.append(addButton)
        }
        if showsLibraryAddButton {
            libraryAddButton.menu = libraryAddMenu
            items.append(libraryAddButton)
        }
        // On the home pager the bottom bar holds the search field
        // (`setHomeTabSearchQuery`).
        if !searchActive, !isHomeTabPage {
            items.append(searchBarButton)
        }
        navigationItem.rightBarButtonItems = items.isEmpty ? nil : items
    }

    /// Opens the page with its search field already holding `text` and the
    /// page filtered by it, keyboard down (a whole-app search result on a full
    /// iPad canvas, so the match is on screen). Clearing the field shows all.
    func showSearch(_ text: String) {
        let search = installedSearchController()
        search.searchBar.text = text
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        updateRightBarButtons(searchActive: true)
        searchQuery = text
        if isViewLoaded { reload() }
    }

    /// Reveals the nav-bar search field and focuses it.
    @objc func searchTapped() {
        let search = installedSearchController()
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        updateRightBarButtons(searchActive: true)
        // Activate on the next turn, once the nav bar has laid the field out:
        // activating in the same turn as installing it often leaves the field
        // unfocused, so the user had to tap it again to get the keyboard.
        DispatchQueue.main.async {
            if search.isActive {
                search.searchBar.becomeFirstResponder()
            } else {
                search.isActive = true
            }
        }
    }

    func didPresentSearchController(_ searchController: UISearchController) {
        DispatchQueue.main.async {
            searchController.searchBar.becomeFirstResponder()
        }
    }

    func updateSearchResults(for searchController: UISearchController) {
        searchQuery = searchController.searchBar.text ?? ""
        reload()
    }

    func didDismissSearchController(_ searchController: UISearchController) {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if needle.isEmpty {
            navigationItem.searchController = nil
            self.searchController = nil
        }
        updateRightBarButtons(searchActive: navigationItem.searchController != nil)
    }

    private func installedSearchController() -> UISearchController {
        if let searchController { return searchController }
        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.delegate = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Search titles"
        search.searchBar.autocapitalizationType = .none
        search.searchBar.returnKeyType = .search
        searchController = search
        definesPresentationContext = true
        return search
    }
}
