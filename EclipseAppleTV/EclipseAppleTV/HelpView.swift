//
//  HelpView.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

// HelpView.swift
import UIKit

protocol HelpViewDelegate: AnyObject {
    func didTapCloseButton()
}

class HelpView: UIView {
    
    weak var delegate: HelpViewDelegate?
    
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Eclipse Help"
        label.textColor = .white
        label.font = UIFont.preferredFont(forTextStyle: .title1)
        label.textAlignment = .center
        return label
    }()
    
    private let helpTextLabel: UILabel = {
        let label = UILabel()
        label.text = """
        • Press Play/Pause to toggle between the grid and fullscreen
        
        • Press Back (Menu) in fullscreen to return to the grid; press it in the grid to exit to Home. Use the ••• button for options
        
        • Swipe Left/Right on a fullscreen photo to move between items (on a video, return to the grid first)
        
        • Press and hold a video in the grid for Loop and Audio (mute) options
        
        • While a video plays, its controls appear on interaction and hide automatically
        
        
        Link Eclipse on your iPhone (Settings → Apple TV) to sync imported media. Phone \
        Shows appear as albums here. Landscape and Vertical are separate libraries — Vertical \
        tiles are 9:16 and fullscreen letterboxes on the TV. Fit / Fill for stills \
        is set from the phone.
        
        Camera, websites, PDFs, countdowns, and polls stay on AirPlay; when \
        both are linked, Eclipse parks black while AirPlay owns those overlays.
        """
        label.textColor = UIColor(white: 0.9, alpha: 1.0) // Lighter, more readable text
        label.font = UIFont.preferredFont(forTextStyle: .body)
        label.textAlignment = .left
        label.numberOfLines = 0
        return label
    }()
    
    private let closeButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Close", for: .normal)
        button.setTitleColor(.white, for: .normal)
        // Focused, tvOS turns the button white: white words on it were unreadable.
        button.setTitleColor(.black, for: .focused)
        button.titleLabel?.font = UIFont.preferredFont(forTextStyle: .headline)
        return button
    }()

    private let copyrightLabel: UILabel = {
        let label = UILabel()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        label.text = "Eclipse \(version) • Copyright © 2026 Moxie LLC. All rights reserved."
        label.textColor = UIColor(white: 0.6, alpha: 1.0)
        label.font = UIFont.preferredFont(forTextStyle: .caption2)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }
    
    private func setupView() {
        // Nearly solid: at 80% the bright tiles behind showed through the text.
        backgroundColor = UIColor.black.withAlphaComponent(0.94)
        isHidden = true
        
        addSubview(titleLabel)
        addSubview(helpTextLabel)
        addSubview(closeButton)
        addSubview(copyrightLabel)
        
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        helpTextLabel.translatesAutoresizingMaskIntoConstraints = false
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        copyrightLabel.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 60),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 40),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -40),
            
            helpTextLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 40),
            helpTextLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 100),
            helpTextLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -100),
            
            closeButton.topAnchor.constraint(equalTo: helpTextLabel.bottomAnchor, constant: 60),
            closeButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            
            copyrightLabel.topAnchor.constraint(greaterThanOrEqualTo: closeButton.bottomAnchor, constant: 24),
            copyrightLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 40),
            copyrightLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -40),
            copyrightLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -40)
        ])
        
        closeButton.addTarget(self, action: #selector(closeButtonTapped), for: .primaryActionTriggered)
        closeButton.accessibilityLabel = "Close help"
        titleLabel.accessibilityTraits = .header
        helpTextLabel.accessibilityLabel = helpTextLabel.text
    }
    
    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [closeButton]
    }

    @objc private func closeButtonTapped() {
        delegate?.didTapCloseButton()
    }
}
