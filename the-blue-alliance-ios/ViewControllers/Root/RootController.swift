import Foundation
import UIKit

enum RootType: CaseIterable {
    case events
    case teams
    case districts
    case myTBA
    case settings
    case more
    case search

    var title: String {
        switch self {
        case .events:
            return "Events"
        case .teams:
            return "Teams"
        case .districts:
            return "Districts"
        case .myTBA:
            return "myTBA"
        case .settings:
            return "Settings"
        case .more:
            return "More"
        case .search:
            return "Search"
        }
    }

    var icon: UIImage? {
        switch self {
        case .events:
            return UIImage.eventIcon
        case .teams:
            return UIImage.teamIcon
        case .districts:
            return UIImage.districtIcon
        case .myTBA:
            return UIImage.starIcon
        case .settings:
            return UIImage.settingsIcon
        case .more:
            return UIImage(systemName: "ellipsis")
        case .search:
            return UIImage(systemName: "magnifyingglass")
        }
    }

    var tabIdentifier: String {
        switch self {
        case .events:
            return "tab.events"
        case .teams:
            return "tab.teams"
        case .districts:
            return "tab.districts"
        case .myTBA:
            return "tab.mytba"
        case .settings:
            return "tab.settings"
        case .more:
            return "tab.more"
        case .search:
            return "tab.search"
        }
    }

    // Search is last so the tab bar renders it as its own trailing pill. On iPhone the bar
    // has five slots and the pill is not exempt from overflow, so at most four tabs sit
    // beside it. Everything else lives behind our own More tab, which keeps the count fixed
    // no matter how many sections are added.
    static let tabs: [RootType] = [.events, .districts, .myTBA, .more, .search]

    static let moreItems: [RootType] = [.teams, .settings]

}

protocol RootController {
    var dependencies: Dependencies { get }
    var pushService: any PushServiceProtocol { get }
}

extension RootController {

    var eventsViewController: EventsContainerViewController {
        return EventsContainerViewController(dependencies: dependencies)
    }

    var teamsViewController: TeamsContainerViewController {
        return TeamsContainerViewController(dependencies: dependencies)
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

    var moreViewController: MoreViewController {
        return MoreViewController(items: RootType.moreItems) {
            self.makeRootViewController(for: $0)
        }
    }

    func makeRootViewController(for type: RootType) -> UIViewController {
        switch type {
        case .events:
            return eventsViewController
        case .teams:
            return teamsViewController
        case .districts:
            return districtsViewController
        case .myTBA:
            return myTBAViewController
        case .settings:
            return settingsViewController
        case .more:
            return moreViewController
        case .search:
            return searchViewController
        }
    }

}
