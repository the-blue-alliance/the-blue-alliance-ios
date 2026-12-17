import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct PushNotificationRouterTests {

    private static func tap(_ userInfo: [String: String]) throws -> UINavigationController {
        let root = UIViewController()
        let window = UIWindow.makeForTesting()
        window.rootViewController = root
        window.makeKeyAndVisible()
        let router = PushNotificationRouter(dependencies: .mock())
        router.rootViewController = root

        let payload = try #require(PushNotificationPayload.parse(userInfo))
        router.handleTap(payload)

        return try #require(root.presentedViewController as? UINavigationController)
    }

    @Test func matchNotificationsOpenTheMatch() throws {
        let navigation = try Self.tap([
            "notification_type": "match_score",
            "match_key": "2025micmp4_f1m2",
            "event_key": "2025micmp4",
        ])
        #expect(navigation.topViewController is MatchViewController)
    }

    @Test func allianceSelectionForAnEventOpensItsAlliances() throws {
        let navigation = try Self.tap([
            "notification_type": "alliance_selection",
            "event_key": "2025micmp4",
        ])
        let alliances = try #require(
            navigation.topViewController as? EventAlliancesContainerViewController
        )
        #expect(navigation.viewControllers.count == 1)

        alliances.alliancesViewController.delegate?.teamSelected(teamKey: "frc2337")
        #expect(navigation.topViewController is TeamAtEventViewController)
    }

    @Test func awardsForAnEventOpenItsAwards() throws {
        let navigation = try Self.tap([
            "notification_type": "awards_posted",
            "event_key": "2025micmp4",
        ])
        let awards = try #require(
            navigation.topViewController as? EventAwardsContainerViewController
        )
        #expect(navigation.viewControllers.count == 1)

        awards.awardsViewController.delegate?.teamSelected(teamKey: "frc2337")
        #expect(navigation.topViewController is TeamAtEventViewController)
    }

    @Test func allianceSelectionForATeamOpensItsSummaryTab() throws {
        let navigation = try Self.tap([
            "notification_type": "alliance_selection",
            "event_key": "2025micmp4",
            "team_key": "frc2337",
        ])
        let teamAtEvent = try #require(navigation.topViewController as? TeamAtEventViewController)
        #expect(teamAtEvent.teamKey == "frc2337")
        #expect(teamAtEvent.eventKey == "2025micmp4")
        #expect(teamAtEvent.currentViewController() === teamAtEvent.summaryViewController)
    }

    @Test func awardsForATeamOpenItsAwardsTab() throws {
        let navigation = try Self.tap([
            "notification_type": "awards_posted",
            "event_key": "2025micmp4",
            "team_key": "frc2337",
        ])
        let teamAtEvent = try #require(navigation.topViewController as? TeamAtEventViewController)
        #expect(teamAtEvent.currentViewController() === teamAtEvent.awardsViewController)
    }

    @Test(arguments: ["schedule_updated", "starting_comp_level"])
    func scheduleNotificationsOpenTheEventsMatchesTab(type: String) throws {
        let navigation = try Self.tap([
            "notification_type": type,
            "event_key": "2025micmp4",
        ])
        let event = try #require(navigation.topViewController as? EventViewController)
        #expect(event.currentViewController() === event.matchesViewController)
    }

    @Test func anEventNotificationWithoutItsEventIsUnhandled() {
        let payload = PushNotificationPayload.parse(["notification_type": "awards_posted"])
        #expect(payload == .unhandled(typeKey: "awards_posted"))
    }
}
