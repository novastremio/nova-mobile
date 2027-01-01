import Flutter
import UIKit

/// Forwards ACTION-VIEW-style links (custom-scheme OAuth returns, magnet
/// links, App/Universal Links) to the Dart side over the `noor/links`
/// EventChannel — the same channel the Android host uses, so Dart routing
/// stays platform-agnostic.
///
/// Links captured before Dart starts listening (cold start) are parked and
/// delivered on first listen, mirroring Android's pendingLink behavior.
final class NoorLinkForwarder: NSObject, FlutterStreamHandler {
    static let shared = NoorLinkForwarder()

    private var sink: FlutterEventSink?
    private var pending: String?
    private var attached = false

    /// Registers the `noor/links` EventChannel on the engine's messenger.
    /// Idempotent: safe to call on every scene connection / URL event.
    func attach(messenger: FlutterBinaryMessenger) {
        guard !attached else { return }
        attached = true
        FlutterEventChannel(name: "noor/links", binaryMessenger: messenger)
            .setStreamHandler(self)
    }

    func forward(_ link: String) {
        if let sink = sink {
            DispatchQueue.main.async { sink(link) }
        } else {
            pending = link
        }
    }

    func onListen(
        withArguments _: Any?,
        eventSink events: @escaping FlutterEventSink
    ) -> FlutterError? {
        sink = events
        if let pending {
            self.pending = nil
            DispatchQueue.main.async { events(pending) }
        }
        return nil
    }

    func onCancel(withArguments _: Any?) -> FlutterError? {
        sink = nil
        return nil
    }
}

class SceneDelegate: FlutterSceneDelegate {
    private var chromeOverlay: NovaChromeOverlay?

    override func sceneDidEnterBackground(_ scene: UIScene) {
        NovaBackgroundDownloads.shared.publishProgressSnapshots()
        NovaNativeControls.shared.cancelPending()
        super.sceneDidEnterBackground(scene)
    }

    var canPresentChrome: Bool {
        if #available(iOS 26.0, *) {
            return UIDevice.current.userInterfaceIdiom == .phone
                && window?.rootViewController is FlutterViewController
        }
        return false
    }

    func setChromePresentation(
        _ state: [String: Any],
        onSelect: @escaping (String, Int) -> Void,
        onAction: @escaping (String, Int, [String: Any]?) -> Void
    ) {
        guard canPresentChrome, let root = window?.rootViewController else { return }
        if chromeOverlay == nil {
            let overlay = NovaChromeOverlay(frame: root.view.bounds)
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            root.view.addSubview(overlay)
            chromeOverlay = overlay
        }
        chromeOverlay?.apply(state, onSelect: onSelect, onAction: onAction)
    }

    func removeChrome() {
        chromeOverlay?.removeFromSuperview()
        chromeOverlay = nil
    }

    override func sceneDidDisconnect(_ scene: UIScene) {
        NovaNativeControls.shared.cancelPending()
        removeChrome()
        super.sceneDidDisconnect(scene)
    }

    // MARK: - Scene lifecycle

    override func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        super.scene(scene, willConnectTo: session, options: connectionOptions)
        attachForwarder()
        // Cold-start deep link (app launched by tapping a noor:// or
        // app.noor.mobile:// URL).
        for context in connectionOptions.urlContexts {
            NoorLinkForwarder.shared.forward(context.url.absoluteString)
        }
    }

    override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        super.scene(scene, openURLContexts: URLContexts)
        attachForwarder()
        // Warm-start deep link (app already running in the background).
        for context in URLContexts {
            NoorLinkForwarder.shared.forward(context.url.absoluteString)
        }
    }

    // MARK: - Helpers

    private func attachForwarder() {
        if let controller = window?.rootViewController as? FlutterViewController {
            NoorLinkForwarder.shared.attach(messenger: controller.binaryMessenger)
        }
    }
}

/// A transparent sibling of Flutter's view. Only the system bar receives taps;
/// all other touches pass through to Flutter. No native destination owns content.
private final class NovaChromeOverlay: UIView, UITabBarDelegate {
    private static let novaRed = UIColor(red: 209.0 / 255.0, green: 59.0 / 255.0, blue: 71.0 / 255.0, alpha: 1)
    private let bar = UITabBar()
    private let libraryChrome = NovaLibraryChrome()
    private let searchButton = UIButton(type: .system)
    private let partyJoinButton = UIButton(type: .system)
    private let compactTabButton = UIButton(type: .system)
    private let compactSearchButton = UIButton(type: .system)
    private let detailBackButton = UIButton(type: .system)
    private let detailShareButton = UIButton(type: .system)
    private let detailMoreButton = UIButton(type: .system)
    private var confirmedId = ""
    private var revision = -1
    private var ids: [String] = []
    private var expandedSearchVisible = false
    private var onIntent: ((String, Int) -> Void)?
    private var onAction: ((String, Int, [String: Any]?) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        bar.delegate = self
        addSubview(bar)
        libraryChrome.translatesAutoresizingMaskIntoConstraints = false
        addSubview(libraryChrome)
        NSLayoutConstraint.activate([
            libraryChrome.leadingAnchor.constraint(equalTo: leadingAnchor),
            libraryChrome.trailingAnchor.constraint(equalTo: trailingAnchor),
            libraryChrome.topAnchor.constraint(equalTo: topAnchor),
            libraryChrome.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.image = UIImage(systemName: "magnifyingglass")
            searchButton.configuration = configuration
        }
        searchButton.accessibilityIdentifier = "search"
        searchButton.translatesAutoresizingMaskIntoConstraints = false
        searchButton.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        addSubview(searchButton)
        NSLayoutConstraint.activate([
            searchButton.widthAnchor.constraint(equalToConstant: 48),
            searchButton.heightAnchor.constraint(equalToConstant: 48),
            searchButton.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12),
            searchButton.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -20)
        ])
        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.image = UIImage(systemName: "person.2")
            partyJoinButton.configuration = configuration
        }
        partyJoinButton.accessibilityIdentifier = "watchParty.join"
        partyJoinButton.translatesAutoresizingMaskIntoConstraints = false
        partyJoinButton.addTarget(self, action: #selector(partyJoinTapped), for: .touchUpInside)
        addSubview(partyJoinButton)
        NSLayoutConstraint.activate([
            partyJoinButton.widthAnchor.constraint(equalToConstant: 48),
            partyJoinButton.heightAnchor.constraint(equalToConstant: 48),
            partyJoinButton.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12),
            partyJoinButton.trailingAnchor.constraint(equalTo: searchButton.leadingAnchor, constant: -8)
        ])
        for (button, symbol, identifier) in [
            (compactTabButton, "house", "dock.currentTab"),
            (compactSearchButton, "magnifyingglass", "dock.search")
        ] {
            if #available(iOS 26.0, *) {
                var configuration = UIButton.Configuration.glass()
                configuration.image = UIImage(systemName: symbol)
                button.configuration = configuration
            }
            button.accessibilityIdentifier = identifier
            button.translatesAutoresizingMaskIntoConstraints = false
            addSubview(button)
        }
        compactSearchButton.translatesAutoresizingMaskIntoConstraints = true
        NSLayoutConstraint.activate([
            compactTabButton.widthAnchor.constraint(equalToConstant: 52),
            compactTabButton.heightAnchor.constraint(equalToConstant: 52),
            compactTabButton.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 20),
            compactTabButton.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -12)
        ])
        compactTabButton.addTarget(self, action: #selector(compactTabTapped), for: .touchUpInside)
        compactSearchButton.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        for (button, symbol, identifier) in [
            (detailBackButton, "chevron.backward", "detail.back"),
            (detailShareButton, "square.and.arrow.up", "detail.share"),
            (detailMoreButton, "ellipsis", "detail.more")
        ] {
            if #available(iOS 26.0, *) {
                var configuration = UIButton.Configuration.glass()
                configuration.image = UIImage(systemName: symbol)
                button.configuration = configuration
            }
            button.accessibilityIdentifier = identifier
            button.isHidden = true
            button.translatesAutoresizingMaskIntoConstraints = false
            addSubview(button)
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: 48),
                button.heightAnchor.constraint(equalToConstant: 48),
                button.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12)
            ])
        }
        NSLayoutConstraint.activate([
            detailBackButton.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
            detailMoreButton.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -16),
            detailShareButton.trailingAnchor.constraint(equalTo: detailMoreButton.leadingAnchor, constant: -8)
        ])
        detailBackButton.addTarget(self, action: #selector(detailBackTapped), for: .touchUpInside)
        detailShareButton.addTarget(self, action: #selector(detailShareTapped), for: .touchUpInside)
        detailMoreButton.showsMenuAsPrimaryAction = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = max(
            52,
            bar.sizeThatFits(CGSize(width: bounds.width, height: 0)).height
        )
        let searchSide = height
        let reservedSearchWidth: CGFloat = expandedSearchVisible ? searchSide + 28 : 0
        let rightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let safeFrame = safeAreaLayoutGuide.layoutFrame
        let barX = safeFrame.minX + (rightToLeft ? reservedSearchWidth : 0)
        bar.frame = CGRect(
            x: barX,
            y: bounds.height - height,
            width: max(0, safeFrame.width - reservedSearchWidth),
            height: height
        )
        let compactSide: CGFloat = expandedSearchVisible ? searchSide : 52
        let searchX = rightToLeft
            ? safeFrame.minX + 20
            : safeFrame.maxX - 20 - compactSide
        compactSearchButton.frame = CGRect(
            x: searchX,
            y: expandedSearchVisible
                ? bar.frame.midY - compactSide / 2
                : safeFrame.maxY - 12 - compactSide,
            width: compactSide,
            height: compactSide
        )
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for button in [detailBackButton, detailShareButton, detailMoreButton] {
            let local = convert(point, to: button)
            if !button.isHidden && button.bounds.contains(local) {
                return button.hitTest(local, with: event)
            }
        }
        for button in [
            searchButton,
            partyJoinButton,
            compactTabButton,
            compactSearchButton
        ] {
            if !button.isHidden, button.frame.contains(point) {
                return button.hitTest(convert(point, to: button), with: event)
            }
        }
        if !libraryChrome.isHidden {
            let local = convert(point, to: libraryChrome)
            if libraryChrome.point(inside: local, with: event) {
                return libraryChrome.hitTest(local, with: event)
            }
        }
        guard !bar.isHidden, bar.frame.contains(point) else { return nil }
        return bar.hitTest(convert(point, to: bar), with: event)
    }

    func apply(
        _ state: [String: Any],
        onSelect: @escaping (String, Int) -> Void,
        onAction: @escaping (String, Int, [String: Any]?) -> Void
    ) {
        guard let nextRevision = state["revision"] as? Int, nextRevision > revision,
              let selected = state["selectedId"] as? String,
              let tabs = state["tabs"] as? [[String: Any]],
              let rtl = state["rtl"] as? Bool,
              let dark = state["dark"] as? Bool,
              let visible = state["visible"] as? Bool,
              let minimized = state["minimized"] as? Bool,
              let expandedSearchVisible = state["expandedSearchVisible"] as? Bool,
              let searchVisible = state["searchVisible"] as? Bool,
              let compactSearchVisible = state["compactSearchVisible"] as? Bool,
              let searchLabel = state["searchLabel"] as? String,
              let active = state["active"] as? Bool else { return }
        revision = nextRevision
        confirmedId = selected
        self.expandedSearchVisible = expandedSearchVisible && selected == "library"
        setNeedsLayout()
        self.onIntent = onSelect
        self.onAction = onAction
        semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        bar.semanticContentAttribute = semanticContentAttribute
        libraryChrome.semanticContentAttribute = semanticContentAttribute
        bar.tintColor = Self.novaRed
        compactTabButton.tintColor = Self.novaRed
        compactSearchButton.tintColor = .white
        searchButton.semanticContentAttribute = semanticContentAttribute
        partyJoinButton.semanticContentAttribute = semanticContentAttribute
        compactTabButton.semanticContentAttribute = semanticContentAttribute
        compactSearchButton.semanticContentAttribute = semanticContentAttribute
        bar.overrideUserInterfaceStyle = dark ? .dark : .light
        let entries = tabs.compactMap { tab -> (String, UITabBarItem)? in
            guard let id = tab["id"] as? String,
                  let title = tab["label"] as? String else { return nil }
            let symbol: String
            switch id {
            case "home": symbol = "house"
            case "anime": symbol = "sparkles"
            case "kids": symbol = "figure.child"
            case "library": symbol = "books.vertical"
            case "settings": symbol = "gearshape"
            default: return nil
            }
            let item = UITabBarItem(title: title, image: UIImage(systemName: symbol), tag: 0)
            item.isEnabled = tab["enabled"] as? Bool ?? true
            return (id, item)
        }
        ids = entries.map { $0.0 }
        bar.setItems(entries.map { $0.1 }, animated: false)
        bar.selectedItem = bar.items?[safe: ids.firstIndex(of: selected)]
        bar.isHidden = !visible || !active || minimized
        if let library = state["library"] as? [String: Any],
           selected == "library",
           visible,
           active {
            libraryChrome.isHidden = false
            libraryChrome.apply(
                library,
                revision: nextRevision,
                rtl: rtl,
                dark: dark,
                onAction: onAction
            )
        } else {
            libraryChrome.isHidden = true
        }
        searchButton.isHidden = !visible || !active || !searchVisible
        searchButton.accessibilityLabel = searchLabel
        searchButton.overrideUserInterfaceStyle = dark ? .dark : .light
        partyJoinButton.isHidden = !visible || !active || !(state["partyJoinVisible"] as? Bool ?? false)
        partyJoinButton.accessibilityLabel = state["partyJoinLabel"] as? String ?? ""
        partyJoinButton.overrideUserInterfaceStyle = dark ? .dark : .light
        let compactVisible = visible && active && minimized
        compactTabButton.isHidden = !compactVisible
        compactTabButton.overrideUserInterfaceStyle = dark ? .dark : .light
        let expandedSearch = visible && active && !minimized && self.expandedSearchVisible
        compactSearchButton.isHidden =
            !(compactVisible && compactSearchVisible) && !expandedSearch
        compactSearchButton.accessibilityLabel = searchLabel
        compactSearchButton.overrideUserInterfaceStyle = dark ? .dark : .light
        if let selectedTab = tabs.first(where: { ($0["id"] as? String) == selected }),
           let title = selectedTab["label"] as? String {
            compactTabButton.accessibilityLabel = title
            let symbol: String
            switch selected {
            case "home": symbol = "house.fill"
            case "anime": symbol = "sparkles"
            case "kids": symbol = "figure.child"
            case "library": symbol = "books.vertical.fill"
            case "settings": symbol = "gearshape.fill"
            default: symbol = "square.grid.2x2"
            }
            if #available(iOS 26.0, *) {
                var configuration = UIButton.Configuration.glass()
                configuration.image = UIImage(systemName: symbol)
                compactTabButton.configuration = configuration
            }
        }
        let detail = state["detail"] as? [String: Any]
        let detailVisible = active
            && detail?["backLabel"] is String
            && detail?["shareLabel"] is String
            && detail?["moreLabel"] is String
            && detail?["menu"] is [[String: Any]]
        detailBackButton.isHidden = !detailVisible
        detailShareButton.isHidden = !detailVisible
        detailMoreButton.isHidden = !detailVisible
        for button in [detailBackButton, detailShareButton, detailMoreButton] {
            button.semanticContentAttribute = semanticContentAttribute
            button.overrideUserInterfaceStyle = dark ? .dark : .light
        }
        if let detail,
           let backLabel = detail["backLabel"] as? String,
           let shareLabel = detail["shareLabel"] as? String,
           let moreLabel = detail["moreLabel"] as? String,
           let menu = detail["menu"] as? [[String: Any]] {
            detailBackButton.accessibilityLabel = backLabel
            detailShareButton.accessibilityLabel = shareLabel
            detailShareButton.isEnabled = detail["shareEnabled"] as? Bool ?? true
            detailMoreButton.accessibilityLabel = moreLabel
            let symbols = [
                "detail.sources": "square.stack",
                "detail.list": "list.bullet",
                "detail.track": "chart.line.uptrend.xyaxis"
            ]
            let actions = menu.compactMap { item -> UIAction? in
                guard let id = item["id"] as? String,
                      let title = item["label"] as? String,
                      let symbol = symbols[id] else { return nil }
                let enabled = item["enabled"] as? Bool ?? false
                return UIAction(
                    title: title,
                    image: UIImage(systemName: symbol),
                    attributes: enabled ? [] : [.disabled]
                ) { [weak self] _ in
                    self?.onAction?(id, nextRevision, nil)
                }
            }
            detailMoreButton.menu = UIMenu(children: actions)
            detailMoreButton.isEnabled = actions.contains { !$0.attributes.contains(.disabled) }
        } else {
            detailMoreButton.menu = nil
        }
        setNeedsLayout()
    }

    @objc private func searchTapped() {
        onAction?("search", revision, nil)
    }

    @objc private func compactTabTapped() {
        onIntent?(confirmedId, revision)
    }

    @objc private func partyJoinTapped() {
        onAction?("watchParty.join", revision, nil)
    }

    @objc private func detailBackTapped() {
        onAction?("detail.back", revision, nil)
    }

    @objc private func detailShareTapped() {
        if detailShareButton.isEnabled {
            onAction?("detail.share", revision, nil)
        }
    }

    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        guard let index = tabBar.items?.firstIndex(of: item), ids.indices.contains(index) else { return }
        let requested = ids[index]
        // UIKit highlights a tap immediately; restore Flutter's confirmed state
        // while its asynchronous Kids gate or route decision runs.
        tabBar.selectedItem = tabBar.items?[safe: ids.firstIndex(of: confirmedId)]
        onIntent?(requested, revision)
    }
}

/// Pinned UIKit chrome for Library. Its opaque backing surface keeps Flutter's
/// scrolling posters below the safe-area header; interaction stays in these
/// UIKit controls and all state changes are sent back to Flutter.
private final class NovaLibraryChrome: UIView {
    private static let novaRed = UIColor(red: 209.0 / 255.0, green: 59.0 / 255.0, blue: 71.0 / 255.0, alpha: 1)

    private let backing = UIView()
    private let titleLabel = UILabel()
    private let headerRow = UIStackView()
    private let downloadButton = UIButton(type: .system)
    private let menuButton = UIButton(type: .system)
    private let segmentScroll = UIScrollView()
    private let segments = UISegmentedControl(items: [])
    private let searchRow = UIStackView()
    private let searchField = UISearchTextField(frame: .zero)
    private let searchIcon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
    private let searchIconContainer = UIView(frame: CGRect(x: 0, y: 0, width: 36, height: 48))
    private let sortButton = UIButton(type: .system)
    private var revision = 0
    private var onAction: ((String, Int, [String: Any]?) -> Void)?
    private var segmentLabels: [String] = []
    private var sortOptions: [[String: Any]] = []
    private var sortValue = "recent"
    private var watchPartyLabel: String?
    private var openTorrentLabel = ""
    private var menuLabel = ""
    private var rtl = false
    private var segmentHeightConstraint: NSLayoutConstraint!
    private var searchHeightConstraint: NSLayoutConstraint!
    private var backingBottomToSearch: NSLayoutConstraint!
    private var backingBottomToSegments: NSLayoutConstraint!

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false

        backing.translatesAutoresizingMaskIntoConstraints = false
        backing.backgroundColor = .systemBackground
        addSubview(backing)

        titleLabel.font = UIFont.preferredFont(forTextStyle: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.75
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureGlass(downloadButton, symbol: "arrow.down.to.line")
        configureGlass(menuButton, symbol: "ellipsis")
        configureGlass(sortButton, symbol: "line.3.horizontal.decrease")
        downloadButton.accessibilityIdentifier = "library.downloads"
        menuButton.accessibilityIdentifier = "library.menu"
        sortButton.accessibilityIdentifier = "library.sort"
        downloadButton.addTarget(self, action: #selector(downloadsTapped), for: .touchUpInside)
        menuButton.showsMenuAsPrimaryAction = true
        sortButton.showsMenuAsPrimaryAction = true

        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.distribution = .fill
        headerRow.spacing = 8
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(downloadButton)
        headerRow.addArrangedSubview(menuButton)

        downloadButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        downloadButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        menuButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        menuButton.heightAnchor.constraint(equalToConstant: 44).isActive = true

        segmentScroll.translatesAutoresizingMaskIntoConstraints = false
        segmentScroll.showsHorizontalScrollIndicator = false
        segmentScroll.alwaysBounceHorizontal = true
        segmentScroll.contentInsetAdjustmentBehavior = .never
        segmentScroll.addSubview(segments)
        segments.translatesAutoresizingMaskIntoConstraints = false
        segments.apportionsSegmentWidthsByContent = false
        segments.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segments.heightAnchor.constraint(equalTo: segmentScroll.frameLayoutGuide.heightAnchor).isActive = true
        NSLayoutConstraint.activate([
            segments.leadingAnchor.constraint(equalTo: segmentScroll.contentLayoutGuide.leadingAnchor),
            segments.trailingAnchor.constraint(equalTo: segmentScroll.contentLayoutGuide.trailingAnchor),
            segments.topAnchor.constraint(equalTo: segmentScroll.frameLayoutGuide.topAnchor),
            segments.bottomAnchor.constraint(equalTo: segmentScroll.frameLayoutGuide.bottomAnchor)
        ])

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.borderStyle = .none
        searchField.backgroundColor = .secondarySystemBackground
        searchField.layer.cornerRadius = 14
        searchField.clipsToBounds = true
        searchField.clearButtonMode = .whileEditing
        searchField.adjustsFontForContentSizeCategory = true
        searchField.accessibilityIdentifier = "library.search"
        searchIcon.tintColor = .secondaryLabel
        searchIcon.contentMode = .scaleAspectFit
        searchIconContainer.addSubview(searchIcon)
        searchIcon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            searchIcon.centerXAnchor.constraint(equalTo: searchIconContainer.centerXAnchor),
            searchIcon.centerYAnchor.constraint(equalTo: searchIconContainer.centerYAnchor),
            searchIcon.widthAnchor.constraint(equalToConstant: 18),
            searchIcon.heightAnchor.constraint(equalToConstant: 18)
        ])
        searchField.leftViewMode = .always
        searchField.addTarget(self, action: #selector(searchChanged), for: .editingChanged)

        searchRow.axis = .horizontal
        searchRow.alignment = .center
        searchRow.spacing = 8
        searchRow.translatesAutoresizingMaskIntoConstraints = false
        searchRow.addArrangedSubview(searchField)
        searchRow.addArrangedSubview(sortButton)
        sortButton.widthAnchor.constraint(equalToConstant: 48).isActive = true
        sortButton.heightAnchor.constraint(equalToConstant: 48).isActive = true

        addSubview(headerRow)
        addSubview(segmentScroll)
        addSubview(searchRow)
        segmentHeightConstraint = segmentScroll.heightAnchor.constraint(equalToConstant: 44)
        searchHeightConstraint = searchRow.heightAnchor.constraint(equalToConstant: 48)
        backingBottomToSearch = backing.bottomAnchor.constraint(equalTo: searchRow.bottomAnchor, constant: 12)
        backingBottomToSegments = backing.bottomAnchor.constraint(equalTo: segmentScroll.bottomAnchor, constant: 12)
        NSLayoutConstraint.activate([
            backing.topAnchor.constraint(equalTo: topAnchor),
            backing.leadingAnchor.constraint(equalTo: leadingAnchor),
            backing.trailingAnchor.constraint(equalTo: trailingAnchor),
            backingBottomToSearch,
            headerRow.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
            headerRow.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -16),
            headerRow.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 8),
            headerRow.heightAnchor.constraint(equalToConstant: 44),
            segmentScroll.leadingAnchor.constraint(equalTo: headerRow.leadingAnchor),
            segmentScroll.trailingAnchor.constraint(equalTo: headerRow.trailingAnchor),
            segmentScroll.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 8),
            segmentHeightConstraint,
            searchRow.leadingAnchor.constraint(equalTo: headerRow.leadingAnchor),
            searchRow.trailingAnchor.constraint(equalTo: headerRow.trailingAnchor),
            searchRow.topAnchor.constraint(equalTo: segmentScroll.bottomAnchor, constant: 8),
            searchHeightConstraint,
            searchField.heightAnchor.constraint(equalTo: searchRow.heightAnchor)
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(contentSizeCategoryChanged),
            name: UIContentSizeCategory.didChangeNotification,
            object: nil
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        for control in [downloadButton, menuButton, segmentScroll, searchField, sortButton] {
            let local = convert(point, to: control)
            if control.bounds.contains(local) { return true }
        }
        return false
    }

    func apply(
        _ state: [String: Any],
        revision: Int,
        rtl: Bool,
        dark: Bool,
        onAction: @escaping (String, Int, [String: Any]?) -> Void
    ) {
        guard let labels = state["segmentLabels"] as? [String],
              labels.count == 3,
              let selected = state["selectedSegment"] as? Int,
              labels.indices.contains(selected),
              let placeholder = state["searchPlaceholder"] as? String,
              let query = state["searchQuery"] as? String,
              let sortLabel = state["sortLabel"] as? String,
              let sortValue = state["sortValue"] as? String,
              let sortOptions = state["sortOptions"] as? [[String: Any]],
              let downloadLabel = state["downloadLabel"] as? String,
              let menuLabel = state["menuLabel"] as? String,
              let openTorrentLabel = state["openTorrentLabel"] as? String,
              let watchPartyVisible = state["watchPartyVisible"] as? Bool else { return }

        self.revision = revision
        self.onAction = onAction
        self.segmentLabels = labels
        self.sortOptions = sortOptions
        self.sortValue = sortValue
        self.menuLabel = menuLabel
        self.openTorrentLabel = openTorrentLabel
        self.watchPartyLabel = watchPartyVisible ? state["watchPartyLabel"] as? String : nil
        self.rtl = rtl

        semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        overrideUserInterfaceStyle = dark ? .dark : .light
        segments.semanticContentAttribute = semanticContentAttribute
        segmentScroll.semanticContentAttribute = semanticContentAttribute
        headerRow.semanticContentAttribute = semanticContentAttribute
        searchRow.semanticContentAttribute = semanticContentAttribute
        searchField.semanticContentAttribute = semanticContentAttribute
        searchField.leftView = rtl ? nil : searchIconContainer
        searchField.rightView = rtl ? searchIconContainer : nil
        searchField.rightViewMode = rtl ? .always : .never
        titleLabel.text = state["title"] as? String ?? ""
        titleLabel.accessibilityLabel = titleLabel.text
        downloadButton.accessibilityLabel = downloadLabel
        menuButton.accessibilityLabel = menuLabel
        sortButton.accessibilityLabel = sortLabel
        searchField.placeholder = placeholder
        searchField.accessibilityLabel = placeholder
        if searchField.text != query { searchField.text = query }
        let showSearch = selected != 2
        searchRow.isHidden = !showSearch
        backingBottomToSearch.isActive = showSearch
        backingBottomToSegments.isActive = !showSearch

        if labels != segmentsTitles {
            segments.removeAllSegments()
            for (index, label) in labels.enumerated() {
                segments.insertSegment(withTitle: label, at: index, animated: false)
            }
        }
        segments.selectedSegmentIndex = selected
        segments.selectedSegmentTintColor = Self.novaRed
        updateSegmentWidths()

        let sortActions = sortOptions.compactMap { option -> UIAction? in
            guard let id = option["id"] as? String,
                  let label = option["label"] as? String else { return nil }
            return UIAction(
                title: label,
                image: id == sortValue ? UIImage(systemName: "checkmark") : nil
            ) { [weak self] _ in
                self?.onAction?("library.sort", self?.revision ?? revision, ["value": id])
            }
        }
        sortButton.menu = UIMenu(children: sortActions)

        var menuActions: [UIAction] = []
        if let watchPartyLabel = self.watchPartyLabel {
            menuActions.append(UIAction(
                title: watchPartyLabel,
                image: UIImage(systemName: "person.2")
            ) { [weak self] _ in
                self?.onAction?("library.watchParty", self?.revision ?? revision, nil)
            })
        }
        menuActions.append(UIAction(
            title: openTorrentLabel,
            image: UIImage(systemName: "magnet")
        ) { [weak self] _ in
            self?.onAction?("library.openTorrent", self?.revision ?? revision, nil)
        })
        menuButton.menu = UIMenu(children: menuActions)
        setNeedsLayout()
    }

    private var segmentsTitles: [String] {
        (0..<segments.numberOfSegments).map { segments.titleForSegment(at: $0) ?? "" }
    }

    private func updateSegmentWidths() {
        let baseFont = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let font = UIFontMetrics(forTextStyle: .footnote).scaledFont(
            for: baseFont,
            compatibleWith: traitCollection
        )
        segments.setTitleTextAttributes(
            [.font: font, .foregroundColor: UIColor.label],
            for: .normal
        )
        segments.setTitleTextAttributes(
            [.font: font, .foregroundColor: UIColor.white],
            for: .selected
        )
        segmentHeightConstraint.constant = max(44, ceil(font.lineHeight + 16))
        let searchFont = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: UIFont.systemFont(ofSize: 17),
            compatibleWith: traitCollection
        )
        searchField.font = searchFont
        searchHeightConstraint.constant = max(48, ceil(searchFont.lineHeight + 16))
        for (index, title) in segmentLabels.enumerated() where index < segments.numberOfSegments {
            let textWidth = (title as NSString).size(withAttributes: [.font: font]).width
            segments.setWidth(ceil(textWidth + 30), forSegmentAt: index)
        }
    }

    @objc private func contentSizeCategoryChanged() { updateSegmentWidths() }

    @objc private func segmentChanged() {
        onAction?("library.segment", revision, ["index": segments.selectedSegmentIndex])
    }

    @objc private func searchChanged() {
        onAction?("library.query", revision, ["query": searchField.text ?? ""])
    }

    @objc private func downloadsTapped() {
        onAction?("library.downloads", revision, nil)
    }

    private func configureGlass(_ button: UIButton, symbol: String) {
        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.image = UIImage(systemName: symbol)
            button.configuration = configuration
        }
        button.tintColor = Self.novaRed
    }
}

private extension Array {
    subscript(safe index: Int?) -> Element? {
        guard let index, indices.contains(index) else { return nil }
        return self[index]
    }
}
