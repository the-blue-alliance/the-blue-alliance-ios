import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct PushNotificationRouterTests {

    private static func screenOpened(by userInfo: [String: String]) throws -> UIViewController? {
        let root = UIViewController()
        let window = UIWindow.makeForTesting()
        window.rootViewController = root
        window.makeKeyAndVisible()
        let router = PushNotificationRouter(dependencies: .mock())
        router.rootViewController = root

        let payload = try #require(PushNotificationPayload.parse(userInfo))
        router.handleTap(payload)

        let navigationController = root.presentedViewController as? UINavigationController
        return navigationController?.viewControllers.first
    }

    @Test func matchNotificationsOpenTheMatch() throws {
        let screen = try Self.screenOpened(by: [
            "notification_type": "match_score",
            "match_key": "2025micmp4_f1m2",
            "event_key": "2025micmp4",
        ])
        #expect(screen is MatchViewController)
    }

    @Test(arguments: ["alliance_selection", "awards_posted"])
    func eventNotificationsOpenTheEvent(type: String) throws {
        let screen = try Self.screenOpened(by: [
            "notification_type": type,
            "event_key": "2025micmp4",
        ])
        #expect(screen is EventViewController)
    }

    @Test func allianceSelectionForATeamOpensTeamAtEvent() throws {
        let screen = try Self.screenOpened(by: [
            "notification_type": "alliance_selection",
            "event_key": "2025micmp4",
            "team_key": "frc2337",
        ])
        let teamAtEvent = try #require(screen as? TeamAtEventViewController)
        #expect(teamAtEvent.teamKey == "frc2337")
        #expect(teamAtEvent.eventKey == "2025micmp4")
    }

    @Test func awardsForATeamOpenItsAwardsTab() throws {
        let screen = try Self.screenOpened(by: [
            "notification_type": "awards_posted",
            "event_key": "2025micmp4",
            "team_key": "frc2337",
        ])
        let teamAtEvent = try #require(screen as? TeamAtEventViewController)
        #expect(teamAtEvent.currentViewController() === teamAtEvent.awardsViewController)
    }

    @Test(arguments: ["schedule_updated", "starting_comp_level"])
    func scheduleNotificationsOpenTheEventsMatches(type: String) throws {
        let screen = try Self.screenOpened(by: [
            "notification_type": type,
            "event_key": "2025micmp4",
        ])
        let event = try #require(screen as? EventViewController)
        #expect(event.currentViewController() === event.matchesViewController)
    }

    @Test func aNotificationMissingItsEventOpensNothing() throws {
        let screen = try Self.screenOpened(by: ["notification_type": "awards_posted"])
        #expect(screen == nil)
    }
}
