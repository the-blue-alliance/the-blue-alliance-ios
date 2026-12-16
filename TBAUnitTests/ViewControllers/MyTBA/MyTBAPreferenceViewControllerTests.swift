import MyTBAKit
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct MyTBAPreferenceViewControllerTests {

    private static func teamPreferences(
        _ dependencies: Dependencies
    ) -> MyTBAPreferenceViewController {
        let team = TeamViewController(teamKey: "frc254", dependencies: dependencies)
        return MyTBAPreferenceViewController(
            subscribableModel: team.subscribableModel,
            dependencies: dependencies
        )
    }

    @Test func switchesMatchWhatTBASends() {
        let dependencies = Dependencies.mock()
        let event = EventViewController(eventKey: "2026casj", dependencies: dependencies)
        let eventPreferences = MyTBAPreferenceViewController(
            subscribableModel: event.subscribableModel,
            dependencies: dependencies
        )

        #expect(
            Self.teamPreferences(dependencies).notificationTypes == [
                .upcomingMatch, .matchScore, .allianceSelection, .awards, .matchVideo,
            ]
        )
        #expect(
            eventPreferences.notificationTypes == [
                .upcomingMatch, .matchScore, .levelStarting, .allianceSelection, .awards,
                .scheduleUpdated, .matchVideo,
            ]
        )
    }

    @Test func turningOffEverySwitchRemovesASubscriptionWithARetiredType() async {
        let dependencies = Dependencies.mock()
        let myTBA = dependencies.myTBA as! MockSessionMyTBA
        let store = dependencies.myTBAStores.subscriptions
        store.upsert(
            MyTBASubscription(
                modelKey: "frc254",
                modelType: .team,
                notifications: [.upcomingMatch, .mediaPosted]
            )
        )
        let controller = Self.teamPreferences(dependencies)

        controller.notifications.removeAll { $0 == .upcomingMatch }
        controller.save()
        for _ in 0..<200 where !store.subscriptions.isEmpty {
            try? await Task.sleep(for: .milliseconds(10))
        }

        #expect(myTBA.savedNotifications == [[]])
        #expect(store.subscriptions.isEmpty)
    }
}
