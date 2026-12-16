import Foundation
import MyTBAKit
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct PhoneRootViewControllerTests {

    private static func makeRoot() -> PhoneRootViewController {
        PhoneRootViewController(
            pushService: MockPushService(),
            dependencies: Dependencies.mock()
        )
    }

    @Test func eventsLeadsAndSearchTrails() {
        let root = Self.makeRoot()
        #expect(
            root.tabs.dropLast().map(\.identifier) == [
                "tab.events", "tab.districts", "tab.mytba", "tab.more",
            ]
        )
        #expect(root.tabs.last is UISearchTab)
    }

    @Test func searchTabHostsTheSearchContainer() {
        let root = Self.makeRoot()
        let navigationController = root.tabs.last?.viewController as? UINavigationController
        #expect(navigationController?.viewControllers.first is SearchContainerViewController)
    }

    @Test func everySectionIsReachable() {
        #expect(Set(RootType.tabs + RootType.moreItems) == Set(RootType.allCases))
    }

}
