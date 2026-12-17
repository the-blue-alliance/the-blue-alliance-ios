import Foundation
import MyTBAKit
import TBAAPI
import UIKit
import PureLayout

protocol Navigatable {
    var additionalRightBarButtonItems: [UIBarButtonItem] { get }
    var containerAccessoryView: UIView? { get }
}

typealias ContainableViewController = UIViewController & Refreshable & Navigatable

class ContainerViewController: UIViewController, Alertable, DependenciesProviding {

    // MARK: - Public Properties

    var navigationTitle: String? {
        didSet {
            setNeedsNavigationItemUpdate()
        }
    }

    var navigationSubtitle: String? {
        didSet {
            setNeedsNavigationItemUpdate()
        }
    }

    var rightBarButtonItems: [UIBarButtonItem] = [] {
        didSet {
            setNeedsNavigationItemUpdate()
        }
    }

    // Read inside `updateProperties()`, so overrides can use observable state and stay current.
    var currentRightBarButtonItems: [UIBarButtonItem] {
        rightBarButtonItems
    }

    let dependencies: Dependencies

    // MARK: - Private View Elements

    lazy var segmentedControlView: UIView = {
        let segmentedControlView = UIView(forAutoLayout: ())
        segmentedControlView.autoSetDimension(.height, toSize: 44.0)
        segmentedControlView.backgroundColor = UIColor.navigationBarTintColor
        segmentedControlView.addSubview(segmentedControl)
        segmentedControl.autoAlignAxis(toSuperviewAxis: .horizontal)
        segmentedControl.autoPinEdge(toSuperviewSafeArea: .leading, withInset: 16.0)
        segmentedControl.autoPinEdge(toSuperviewSafeArea: .trailing, withInset: 16.0)
        return segmentedControlView
    }()
    private var segmentedControl: UISegmentedControl

    private let containerView: UIView = UIView()
    private let viewControllers: [any ContainableViewController]
    private var shownAccessoryView: UIView?
    lazy var rootStackView: UIStackView = {
        var arrangedSubviews = [containerView]
        if segmentedControl.numberOfSegments > 1 {
            arrangedSubviews.insert(segmentedControlView, at: 0)
        }
        let stackView = UIStackView(arrangedSubviews: arrangedSubviews)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        return stackView
    }()

    private lazy var offlineEventView: UIView = {
        let offlineEventLabel = UILabel(forAutoLayout: ())
        offlineEventLabel.text =
            "It looks like this event hasn't posted any results recently. It's possible that the internet connection at the event is down. The event's information might be out of date."
        offlineEventLabel.textColor = UIColor.dangerDarkRed
        offlineEventLabel.numberOfLines = 0
        offlineEventLabel.textAlignment = .center
        offlineEventLabel.font = UIFont.preferredFont(forTextStyle: UIFont.TextStyle.footnote)

        let offlineEventView = UIView(forAutoLayout: ())
        offlineEventView.addSubview(offlineEventLabel)
        offlineEventLabel.autoPinEdgesToSuperviewSafeArea(
            with: UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        )
        offlineEventView.backgroundColor = UIColor.dangerRed
        return offlineEventView
    }()

    init(
        viewControllers: [any ContainableViewController],
        navigationTitle: String? = nil,
        navigationSubtitle: String? = nil,
        segmentedControlTitles: [String]? = nil,
        dependencies: Dependencies
    ) {
        self.viewControllers = viewControllers
        self.dependencies = dependencies

        self.navigationTitle = navigationTitle
        self.navigationSubtitle = navigationSubtitle

        segmentedControl = UISegmentedControl(items: segmentedControlTitles)
        segmentedControl.selectedSegmentIndex = 0
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        segmentedControl.setTitleTextAttributes(
            [.foregroundColor: UIColor.white],
            for: .normal
        )
        segmentedControl.setTitleTextAttributes(
            [.foregroundColor: UIColor.white],
            for: .selected
        )
        segmentedControl.selectedSegmentTintColor = UIColor.segmentedControlSelectedColor
        segmentedControl.backgroundColor = UIColor.segmentedControlBackgroundColor

        super.init(nibName: nil, bundle: nil)

        segmentedControl.addAction(
            UIAction { [weak self] _ in self?.updateSegmentedControlViews() },
            for: .valueChanged
        )
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        // Shows through the transparent navigation bar.
        view.backgroundColor = UIColor.navigationBarTintColor
        view.addSubview(rootStackView)

        rootStackView.autoPinEdge(toSuperviewSafeArea: .top)
        rootStackView.autoPinEdgesToSuperviewEdges(with: .zero, excludingEdge: .top)

        setNeedsUpdateProperties()
    }

    override func updateProperties() {
        super.updateProperties()

        // Some containers only set `title`, which UIKit copies to the navigation item.
        navigationItem.title = navigationTitle ?? title
        navigationItem.subtitle = navigationSubtitle
        navigationItem.setRightBarButtonItems(
            currentRightBarButtonItems
                + (currentViewController()?.additionalRightBarButtonItems ?? []),
            animated: false
        )
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        updateSegmentedControlViews()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // Going forward or presenting over this screen shouldn't cancel its refreshes.
        if isMovingFromParent {
            cancelRefreshes()
        }
    }

    // MARK: - Public Methods

    func switchedToIndex(_ index: Int) {}

    func showTab(_ viewController: any ContainableViewController) {
        guard let index = viewControllers.firstIndex(where: { $0 === viewController }) else {
            return
        }
        segmentedControl.selectedSegmentIndex = index
        if isViewLoaded {
            updateSegmentedControlViews()
        }
    }

    func currentViewController() -> (any ContainableViewController)? {
        if viewControllers.count == 1, let viewController = viewControllers.first {
            return viewController
        } else if viewControllers.count > 0,
            viewControllers.count > segmentedControl.selectedSegmentIndex
        {
            return viewControllers[segmentedControl.selectedSegmentIndex]
        }
        return nil
    }

    static func yearSubtitle(_ year: Int?) -> String {
        if let year = year {
            return "\(year)"
        } else {
            return "----"
        }
    }

    func showOfflineEventMessage(shouldShow: Bool, animated: Bool = true) {
        if shouldShow {
            if !rootStackView.arrangedSubviews.contains(offlineEventView) {
                if animated {
                    offlineEventView.isHidden = true
                }
                rootStackView.addArrangedSubview(offlineEventView)
                if animated {
                    // Matches the duration of iOS's own push and present animations.
                    UIView.animate(withDuration: 0.35) {
                        self.offlineEventView.isHidden = false
                    }
                }
            }
        } else {
            if animated {
                if rootStackView.arrangedSubviews.contains(offlineEventView) {
                    UIView.animate(
                        withDuration: 0.35,
                        animations: {
                            self.offlineEventView.isHidden = true
                        },
                        completion: { (_) in
                            self.rootStackView.removeArrangedSubview(self.offlineEventView)
                            if self.offlineEventView.superview != nil {
                                self.offlineEventView.removeFromSuperview()
                            }
                            self.offlineEventView.isHidden = false
                        }
                    )
                }
            } else {
                if rootStackView.arrangedSubviews.contains(offlineEventView) {
                    rootStackView.removeArrangedSubview(offlineEventView)
                }
                if offlineEventView.superview != nil {
                    self.offlineEventView.removeFromSuperview()
                }
            }
        }
    }

    // MARK: - Private Methods

    private func setNeedsNavigationItemUpdate() {
        guard isViewLoaded else { return }
        setNeedsUpdateProperties()
    }

    private func updateSegmentedControlViews() {
        if let viewController = currentViewController() {
            show(viewController)
        }
        setNeedsUpdateProperties()
    }

    // Tabs are added when first shown, so opening a screen doesn't load all of them.
    private func show(_ shownViewController: any ContainableViewController) {
        if shownViewController.parent !== self {
            addChild(shownViewController)
            containerView.addSubview(shownViewController.view)
            shownViewController.view.autoPinEdgesToSuperviewEdges()
            shownViewController.enableRefreshing()
            shownViewController.didMove(toParent: self)
        }
        for viewController in viewControllers where viewController.parent === self {
            viewController.view.isHidden = viewController !== shownViewController
        }
        showAccessoryView(of: shownViewController)
        shownViewController.refresh()
        switchedToIndex(segmentedControl.selectedSegmentIndex)
    }

    private func showAccessoryView(of viewController: any ContainableViewController) {
        let accessoryView = viewController.containerAccessoryView
        guard accessoryView !== shownAccessoryView else { return }
        shownAccessoryView?.removeFromSuperview()
        if let accessoryView,
            let index = rootStackView.arrangedSubviews.firstIndex(of: containerView)
        {
            rootStackView.insertArrangedSubview(accessoryView, at: index)
        }
        shownAccessoryView = accessoryView
    }

    private func cancelRefreshes() {
        // Canceling a tab that was never shown would load its view.
        for viewController in viewControllers where viewController.currentRefreshTask != nil {
            viewController.cancelRefresh()
        }
    }

}
