//
//  WelcomeViewController.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import UIKit

/// The short welcome shown once at first launch (and again from Settings):
/// three swipeable screens, Skip on each, and one button that moves on.
final class WelcomeViewController: UIViewController, UIScrollViewDelegate {

    private let pages: [WelcomePage]
    private let offersFirstShow: Bool
    /// Called after the welcome has closed from its last button, only when it
    /// offered a first Show.
    private let onCreateFirstShow: (() -> Void)?

    private let pager = UIScrollView()
    private let pagerContent = UIStackView()
    private let pageControl = UIPageControl()
    private let primaryButton = UIButton(type: .system)
    private let skipButton = UIButton(type: .system)
    private(set) var pageIndex = 0
    /// True while Next / the dots slide the pager, so a layout pass does not
    /// cut the slide short.
    private var isSlidingToPage = false
    /// The first picture rises in once, as the welcome opens; after that the
    /// pictures move with the pager (`updatePictureMotion`).
    private var hasPlayedEntrance = false

    init(
        pages: [WelcomePage] = WelcomePage.all,
        offersFirstShow: Bool,
        onCreateFirstShow: (() -> Void)? = nil
    ) {
        self.pages = pages
        self.offersFirstShow = offersFirstShow
        self.onCreateFirstShow = onCreateFirstShow
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .formSheet
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setUpSkip()
        setUpBottom()
        setUpPager()
        refreshChrome()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Hidden before the sheet slides up, so the picture is never seen and then snatched away.
        if !hasPlayedEntrance { pageView(at: pageIndex)?.art.prepareEntrance() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasPlayedEntrance else { return }
        hasPlayedEntrance = true
        pageView(at: pageIndex)?.art.playEntrance()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Keep the same screen in front through a rotation or resize.
        let target = CGFloat(pageIndex) * pager.bounds.width
        if !pager.isDragging, !pager.isDecelerating, !isSlidingToPage,
           abs(pager.contentOffset.x - target) > 0.5 {
            pager.contentOffset.x = target
        }
        updatePictureMotion()
    }

    // MARK: - Setup

    private func setUpSkip() {
        var config = UIButton.Configuration.plain()
        config.title = "Skip"
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        skipButton.configuration = config
        skipButton.titleLabel?.adjustsFontForContentSizeCategory = true
        skipButton.accessibilityHint = "Closes the welcome."
        skipButton.addTarget(self, action: #selector(skipTapped), for: .touchUpInside)
        skipButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(skipButton)
        NSLayoutConstraint.activate([
            skipButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            skipButton.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8
            ),
            skipButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    private func setUpBottom() {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .large
        config.buttonSize = .large
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = UIFont.preferredFont(forTextStyle: .headline)
            return outgoing
        }
        primaryButton.configuration = config
        primaryButton.addTarget(self, action: #selector(primaryTapped), for: .touchUpInside)

        pageControl.numberOfPages = pages.count
        pageControl.pageIndicatorTintColor = .tertiaryLabel
        pageControl.currentPageIndicatorTintColor = .label
        pageControl.addTarget(self, action: #selector(pageControlChanged), for: .valueChanged)

        for item in [pageControl, primaryButton] as [UIView] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        let guide = view.safeAreaLayoutGuide
        let buttonWidth = primaryButton.widthAnchor.constraint(equalToConstant: 360)
        buttonWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            primaryButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -16),
            primaryButton.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            primaryButton.leadingAnchor.constraint(greaterThanOrEqualTo: guide.leadingAnchor, constant: 24),
            primaryButton.trailingAnchor.constraint(lessThanOrEqualTo: guide.trailingAnchor, constant: -24),
            buttonWidth,
            primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50),
            pageControl.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            pageControl.bottomAnchor.constraint(equalTo: primaryButton.topAnchor, constant: -8)
        ])
    }

    private func setUpPager() {
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.delegate = self
        pager.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pager)

        pagerContent.axis = .horizontal
        pagerContent.translatesAutoresizingMaskIntoConstraints = false
        pager.addSubview(pagerContent)

        NSLayoutConstraint.activate([
            pager.topAnchor.constraint(equalTo: skipButton.bottomAnchor),
            pager.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pager.bottomAnchor.constraint(equalTo: pageControl.topAnchor, constant: -4),
            pagerContent.topAnchor.constraint(equalTo: pager.contentLayoutGuide.topAnchor),
            pagerContent.bottomAnchor.constraint(equalTo: pager.contentLayoutGuide.bottomAnchor),
            pagerContent.leadingAnchor.constraint(equalTo: pager.contentLayoutGuide.leadingAnchor),
            pagerContent.trailingAnchor.constraint(equalTo: pager.contentLayoutGuide.trailingAnchor),
            pagerContent.heightAnchor.constraint(equalTo: pager.frameLayoutGuide.heightAnchor)
        ])
        for page in pages {
            let pageView = WelcomePageView(page: page)
            pagerContent.addArrangedSubview(pageView)
            pageView.widthAnchor.constraint(equalTo: pager.frameLayoutGuide.widthAnchor).isActive = true
        }
    }

    // MARK: - Paging

    private func refreshChrome() {
        pageControl.currentPage = pageIndex
        primaryButton.configuration?.title = WelcomeRule.primaryTitle(
            pageIndex: pageIndex, pageCount: pages.count, offersFirstShow: offersFirstShow
        )
        let isLast = pageIndex >= pages.count - 1
        // The last screen's button already closes; Skip beside it would be a second way out.
        skipButton.alpha = isLast && !offersFirstShow ? 0 : 1
        skipButton.isAccessibilityElement = skipButton.alpha > 0
    }

    private func go(to index: Int, animated: Bool) {
        let clamped = min(max(index, 0), pages.count - 1)
        pageIndex = clamped
        refreshChrome()
        let moves = animated && !UIAccessibility.isReduceMotionEnabled
        let target = CGPoint(x: CGFloat(clamped) * pager.bounds.width, y: 0)
        guard moves, abs(pager.contentOffset.x - target.x) > 0.5 else {
            pager.setContentOffset(target, animated: false)
            announceCurrentPage()
            return
        }
        isSlidingToPage = true
        pager.setContentOffset(target, animated: true)
    }

    /// Tells VoiceOver the screen changed, once the slide has ended: announced
    /// mid-slide, the system scrolled the pager on by a whole extra screen.
    private func announceCurrentPage() {
        let page = pagerContent.arrangedSubviews[pageIndex]
        UIAccessibility.post(notification: .screenChanged, argument: page)
    }

    private func pageView(at index: Int) -> WelcomePageView? {
        guard pagerContent.arrangedSubviews.indices.contains(index) else { return nil }
        return pagerContent.arrangedSubviews[index] as? WelcomePageView
    }

    /// Each picture follows the pager frame by frame (a finger, Next or the
    /// dots alike), so it assembles as its screen slides in and never pops.
    private func updatePictureMotion() {
        let width = pager.bounds.width
        guard width > 0 else { return }
        for index in pagerContent.arrangedSubviews.indices {
            let position = (CGFloat(index) * width - pager.contentOffset.x) / width
            pageView(at: index)?.art.setScrollPosition(position)
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        isSlidingToPage = false
        announceCurrentPage()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updatePictureMotion()
        guard scrollView.bounds.width > 0, scrollView.isDragging || scrollView.isDecelerating else { return }
        let index = Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded())
        let clamped = min(max(index, 0), pages.count - 1)
        guard clamped != pageIndex else { return }
        pageIndex = clamped
        refreshChrome()
    }

    // MARK: - Actions

    @objc private func pageControlChanged() {
        go(to: pageControl.currentPage, animated: true)
    }

    @objc private func skipTapped() {
        dismiss(animated: true)
    }

    @objc private func primaryTapped() {
        guard pageIndex >= pages.count - 1 else {
            go(to: pageIndex + 1, animated: true)
            return
        }
        let create = offersFirstShow ? onCreateFirstShow : nil
        dismiss(animated: true) { create?() }
    }
}

// MARK: - One screen

/// Picture, kicker, title and a sentence, centred; scrolls when large text needs the room.
private final class WelcomePageView: UIScrollView {

    let art: WelcomeArtView

    init(page: WelcomePage) {
        art = WelcomeArtView(art: page.art, tint: page.tint)
        super.init(frame: .zero)
        alwaysBounceVertical = false
        showsVerticalScrollIndicator = false
        clipsToBounds = false

        let kicker = UILabel()
        kicker.text = page.kicker
        kicker.font = UIFontMetrics(forTextStyle: .footnote)
            .scaledFont(for: .systemFont(ofSize: 13, weight: .heavy))
        kicker.textColor = page.tint
        kicker.accessibilityElementsHidden = true

        let title = UILabel()
        title.text = page.title
        title.font = UIFontMetrics(forTextStyle: .title1)
            .scaledFont(for: .systemFont(ofSize: 30, weight: .bold))
        title.accessibilityTraits = .header

        let body = UILabel()
        body.text = page.body
        body.font = .preferredFont(forTextStyle: .body)
        body.textColor = .secondaryLabel

        for label in [kicker, title, body] {
            label.numberOfLines = 0
            label.textAlignment = .center
            label.adjustsFontForContentSizeCategory = true
        }

        let stack = UIStackView(arrangedSubviews: [art, kicker, title, body])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.setCustomSpacing(36, after: art)
        stack.setCustomSpacing(6, after: kicker)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let centred = stack.centerYAnchor.constraint(equalTo: contentLayoutGuide.centerYAnchor)
        let textWidth = stack.widthAnchor.constraint(equalToConstant: 420)
        textWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            art.widthAnchor.constraint(equalToConstant: WelcomeArtView.canvas.width),
            art.heightAnchor.constraint(equalToConstant: WelcomeArtView.canvas.height),

            contentLayoutGuide.widthAnchor.constraint(equalTo: frameLayoutGuide.widthAnchor),
            contentLayoutGuide.heightAnchor.constraint(greaterThanOrEqualTo: frameLayoutGuide.heightAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentLayoutGuide.bottomAnchor, constant: -16),
            centred,
            stack.centerXAnchor.constraint(equalTo: frameLayoutGuide.centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: frameLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: frameLayoutGuide.trailingAnchor, constant: -24),
            textWidth
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
