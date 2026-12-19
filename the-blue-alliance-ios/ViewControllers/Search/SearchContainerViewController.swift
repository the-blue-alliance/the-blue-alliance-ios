import Foundation
import UIKit
import PureLayout

class SearchContainerViewController: ContainerViewController {

    private let searchViewController: SearchViewController

    private lazy var searchController: UISearchController = {
        let searchController = UISearchController(searchResultsController: nil)
        searchController.searchResultsUpdater = searchViewController
        searchController.delegate = searchViewController
        searchController.obscuresBackgroundDuringPresentation = false
        // Search starts when the tab opens; by default the bar would show and then collapse.
        searchController.hidesNavigationBarDuringPresentation = false
        searchController.searchBar.placeholder = "Search teams and events"
        searchController.searchBar.autocapitalizationType = .words
        return searchController
    }()

    init(dependencies: Dependencies) {
        searchViewController = SearchViewController(dependencies: dependencies)

        super.init(
            viewControllers: [searchViewController],
            navigationTitle: "Search",
            segmentedControlTitles: SearchScope.allCases.map { $0.title },
            dependencies: dependencies
        )

        tabBarItem.image = RootType.search.icon

        searchViewController.delegate = self
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        navigationItem.searchController = searchController
        navigationItem.preferredSearchBarPlacement = .integratedCentered
        definesPresentationContext = true
    }

    // The segmented control filters the one child rather than switching between children.
    override func switchedToIndex(_ index: Int) {
        guard index < SearchScope.allCases.count else { return }
        searchViewController.scope = SearchScope.allCases[index]
    }

}

extension SearchContainerViewController: SearchContainerDelegate, SearchViewControllerDelegate {}
