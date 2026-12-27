//
//  LibraryGridViewController+LiveControls.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// The iPhone's row of Screenshot, Lock, Freeze and Blackout: under the header,
/// above the preview, upright and sideways.
extension LibraryGridViewController {

    private static let liveControlsRowHeight: CGFloat = 44
    /// Above the preview: a 2 pt lead, the row, then 6 pt.
    private static let liveControlsBlock = liveControlsRowHeight + 8

    /// How far the row pushes the preview below its usual top margin.
    var liveControlsExtent: CGFloat {
        guard liveControlsRow != nil, isShowMode, showsLiveHero else { return 0 }
        return Self.liveControlsBlock - headerInset
    }

    /// Places the row once, then keeps it and the preview's top in step with
    /// the page. Which buttons show is the header's business.
    func syncLiveControlsRow() {
        guard let row = liveControlsRow else { return }
        if row.superview !== view {
            view.addSubview(row)
            NSLayoutConstraint.activate([
                row.topAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2
                ),
                row.centerXAnchor.constraint(equalTo: liveHeader.centerXAnchor),
                row.heightAnchor.constraint(equalToConstant: Self.liveControlsRowHeight)
            ])
        }
        row.isHidden = !(isShowMode && showsLiveHero)
        let top = headerInset + liveControlsExtent
        heroTopConstraint?.constant = top
        sideBySideHeroTopConstraint?.constant = top
        view.bringSubviewToFront(row)
    }
}
