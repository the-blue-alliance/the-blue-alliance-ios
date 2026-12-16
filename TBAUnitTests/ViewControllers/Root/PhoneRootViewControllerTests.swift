import Foundation
import MyTBAKit
import Testing
import UIKit
import UserNotifications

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

    @Test(arguments: [(.denied, "!"), (.authorized, nil)] as [(UNAuthorizationStatus, String?)])
    func myTBATabIsBadgedWhileNotificationsAreOff(
        status: UNAuthorizationStatus,
        badge: String?
    ) async {
        let dependencies = Dependencies.mock(authorizationStatus: status)
        (dependencies.authService as! MockAuthService).isSignedIn = true
        dependencies.myTBAStores.subscriptions.upsert(
            MyTBASubscription(modelKey: "frc254", modelType: .team, notifications: [.matchScore])
        )
        await dependencies.myTBASession.updateNotificationStatus()
        let root = PhoneRootViewController(
            pushService: MockPushService(),
            dependencies: dependencies
        )

        root.updateProperties()

        #expect(root.tab(forIdentifier: "tab.mytba")?.badgeValue == badge)
    }

    @Test func everySectionIsReachable() {
        #expect(Set(RootType.tabs + RootType.moreItems) == Set(RootType.allCases))
    }

}
