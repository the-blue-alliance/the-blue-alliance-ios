import Foundation
import TBAAPI
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct EventViewControllerTests {

    private static func status(downEventKeys: [String]) -> AppStatus {
        AppStatus(
            currentSeason: 2026,
            maxSeason: 2026,
            minAppVersion: -1,
            latestAppVersion: -1,
            isDatafeedDown: false,
            downEventKeys: downEventKeys,
            kickoffDate: nil
        )
    }

    @Test func offlineBannerFollowsTheStatusService() {
        let dependencies = Dependencies.mock()
        let statusService = dependencies.statusService as! MockStatusService
        let controller = EventViewController(eventKey: "2026casj", dependencies: dependencies)
        controller.loadViewIfNeeded()
        controller.updatePropertiesIfNeeded()
        let onlineCount = controller.rootStackView.arrangedSubviews.count

        statusService.status = Self.status(downEventKeys: ["2026casj"])
        controller.updatePropertiesIfNeeded()
        #expect(controller.rootStackView.arrangedSubviews.count == onlineCount + 1)

        statusService.status = Self.status(downEventKeys: [])
        controller.updatePropertiesIfNeeded()
        #expect(controller.rootStackView.arrangedSubviews.count == onlineCount)
    }

    private static func event(eventType: EventType = ._0) -> Event {
        Event(
            key: "2026casj",
            name: "Silicon Valley Regional",
            eventCode: "casj",
            eventType: eventType,
            startDate: "2026-03-26",
            endDate: "2026-03-29",
            year: 2026,
            eventTypeString: "Regional",
            week: 4,
            webcasts: [],
            divisionKeys: [],
            parentEventKey: nil
        )
    }

    @Test func anEventOpenedByKeyIsTitledWithItsNameUntilItLoads() {
        let dependencies = Dependencies.mock()
        let named = EventViewController(
            eventKey: "2026casj",
            name: "Silicon Valley Regional",
            dependencies: dependencies
        )
        #expect(named.navigationTitle == "2026 Silicon Valley Regional")

        let unnamed = EventViewController(eventKey: "2026casj", dependencies: dependencies)
        #expect(unnamed.navigationTitle == "Event")
    }

    @Test func alliancesAndAwardsOpenedByKeyHaveTheirTitleAndLoadTheEventName() async {
        let event = Self.event()
        let api = MockTBAAPI()
        api.eventsByKey[event.key] = event
        let dependencies = Dependencies.mock(api: api)
        let screens: [(controller: ContainerViewController, title: String)] = [
            (
                EventAlliancesContainerViewController(
                    eventKey: event.key,
                    dependencies: dependencies
                ),
                "Alliances"
            ),
            (
                EventAwardsContainerViewController(eventKey: event.key, dependencies: dependencies),
                "Awards"
            ),
        ]
        for screen in screens {
            #expect(screen.controller.navigationTitle == screen.title)
            #expect(screen.controller.navigationSubtitle == nil)

            screen.controller.loadViewIfNeeded()
            for _ in 0..<200 where screen.controller.navigationSubtitle == nil {
                try? await Task.sleep(for: .milliseconds(10))
            }
            #expect(screen.controller.navigationSubtitle == "@ \(event.friendlyNameWithYear)")
        }
    }

    @Test func aTeamInDistrictPointsOpensItsTeamAtEvent() throws {
        let container = EventDistrictPointsContainerViewController(
            event: Self.event(),
            dependencies: .mock()
        )
        let navigationController = UINavigationController(rootViewController: container)

        container.districtPointsViewController.delegate?.teamSelected(teamKey: "frc2337")

        let teamAtEvent = try #require(
            navigationController.topViewController as? TeamAtEventViewController
        )
        #expect(teamAtEvent.teamKey == "frc2337")
        #expect(teamAtEvent.eventKey == "2026casj")
    }

    @Test func eventScreensArePushedWithTheirTitleAndTheEvent() {
        let event = Self.event()
        let screens: [(show: (EventViewController) -> Void, title: String)] = [
            ({ $0.showAlliances() }, "Alliances"),
            ({ $0.showAwards() }, "Awards"),
            ({ $0.showDistrictPoints() }, "Regional Pool Points"),
        ]
        for screen in screens {
            let controller = EventViewController(event: event, dependencies: Dependencies.mock())
            let navigationController = UINavigationController(rootViewController: controller)
            screen.show(controller)

            let pushed = navigationController.topViewController
            #expect(pushed !== controller)
            pushed?.loadViewIfNeeded()
            pushed?.updatePropertiesIfNeeded()
            #expect(pushed?.navigationItem.title == screen.title)
            #expect(pushed?.navigationItem.subtitle == "@ \(event.friendlyNameWithYear)")
        }
    }

    @Test func districtEventsPushDistrictPoints() {
        let controller = EventViewController(
            event: Self.event(eventType: ._1),
            dependencies: Dependencies.mock()
        )
        let navigationController = UINavigationController(rootViewController: controller)
        controller.showDistrictPoints()

        let pushed = navigationController.topViewController
        pushed?.loadViewIfNeeded()
        pushed?.updatePropertiesIfNeeded()
        #expect(pushed?.navigationItem.title == "District Points")
    }

}
