import Foundation
import UIKit

enum RootType: CaseIterable {
    case events
    case districts
    case myTBA
    case settings
    case search

    var title: String {
        switch self {
        case .events:
            return "Events"
        case .districts:
            return "Districts"
        case .myTBA:
            return "myTBA"
        case .settings:
            return "Settings"
        case .search:
            return "Search"
        }
    }

    var icon: UIImage? {
        switch self {
        case .events:
            return UIImage.eventIcon
        case .districts:
            return UIImage.districtIcon
        case .myTBA:
            return UIImage.starIcon
        case .settings:
            return UIImage.settingsIcon
        case .search:
            return UIImage(systemName: "magnifyingglass")
        }
    }

    var tabIdentifier: String {
        switch self {
        case .events:
            return "tab.events"
        case .districts:
            return "tab.districts"
        case .myTBA:
            return "tab.mytba"
        case .settings:
            return "tab.settings"
        case .search:
            return "tab.search"
        }
    }

    // Search is last so the tab bar renders it as its own trailing pill. On iPhone the bar
    // has five slots and the pill is not exempt from overflow, so at most four tabs sit
    // beside it.
    static let tabs: [RootType] = [.events, .districts, .myTBA, .settings, .search]

}

protocol RootController {
    var dependencies: Dependencies { get }
    var pushService: any PushServiceProtocol { get }
}

extension RootController {

    var eventsViewController: EventsContainerViewController {
        return EventsContainerViewController(dependencies: dependencies)
    }

    var districtsViewController: DistrictsContainerViewController {
        return DistrictsContainerViewController(dependencies: dependencies)
    }

    var settingsViewController: SettingsViewController {
        return SettingsViewController(
            pushService: pushService,
            dependencies: dependencies
        )
    }

    var myTBAViewController: MyTBAViewController {
        return MyTBAViewController(dependencies: dependencies)
    }

    var searchViewController: SearchContainerViewController {
        return SearchContainerViewController(dependencies: dependencies)
    }

    func makeRootViewController(for type: RootType) -> UIViewController {
        switch type {
        case .events:
            return eventsViewController
        case .districts:
            return districtsViewController
        case .myTBA:
            return myTBAViewController
        case .settings:
            return settingsViewController
        case .search:
            return searchViewController
        }
    }

}
