import Foundation
import TBAAPI
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct TeamAtRegionalViewControllerTests {

    private static func container() -> TeamAtRegionalViewController {
        TeamAtRegionalViewController(teamKey: "frc7332", year: 2025, dependencies: .mock())
    }

    @Test func isTitledWithTheTeamAndTheYearsPool() {
        let container = Self.container()
        container.loadViewIfNeeded()
        container.updatePropertiesIfNeeded()

        #expect(container.navigationItem.title == "Team 7332")
        #expect(container.navigationItem.subtitle == "@ 2025 Regional Pool")
    }

    @Test func anEventOpensItsTeamAtEvent() throws {
        let container = Self.container()
        let navigationController = UINavigationController(rootViewController: container)

        container.regionalTeamSummaryViewController.delegate?.eventSelected(
            eventKey: "2025casj"
        )

        let teamAtEvent = try #require(
            navigationController.topViewController as? TeamAtEventViewController
        )
        #expect(teamAtEvent.teamKey == "frc7332")
        #expect(teamAtEvent.eventKey == "2025casj")
    }

    @Test func theSummaryShowsAdjustmentsAfterTheBonusesAndQualificationLast() async {
        let api = MockTBAAPI()
        api.regionalRankingsByYear[2025] = [
            RegionalRanking(
                teamKey: "frc7332",
                rank: 3,
                rookieBonus: 5,
                singleEventBonus: 0,
                pointTotal: 74,
                eventPoints: [
                    RegionalRanking.EventPointsPayloadPayload(
                        total: 72,
                        alliancePoints: 16,
                        elimPoints: 20,
                        awardPoints: 5,
                        eventKey: "2025casj",
                        qualPoints: 31
                    )
                ],
                adjustments: -3
            )
        ]
        api.regionalAdvancementByYear[2025] = [
            "frc7332": RegionalAdvancement(
                cmp: true,
                cmpStatus: .eventQualified,
                qualifyingEvent: "2025casj",
                qualifyingAwardName: "Regional Winner"
            )
        ]
        let controller = RegionalTeamSummaryViewController(
            teamKey: "frc7332",
            year: 2025,
            dependencies: .mock(api: api)
        )
        controller.loadViewIfNeeded()
        controller.refresh()
        for _ in 0..<200 where controller.isRefreshing {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let table: UITableView = controller.tableView
        let rows: [String] = (0..<table.numberOfRows(inSection: 0)).compactMap { row in
            let cell = table.dataSource?.tableView(
                table,
                cellForRowAt: IndexPath(row: row, section: 0)
            )
            guard let cell = cell as? ReverseSubtitleTableViewCell else { return nil }
            return "\(cell.titleLabel.text ?? ""): \(cell.subtitleLabel.text ?? "")"
        }
        #expect(
            rows == [
                "Regional Pool Rank: 3rd",
                "2025casj: 72 Points",
                "Rookie Bonus: 5 Points",
                "Adjustments: -3 Points",
                "Total Points: 74 Points",
                "Championship Qualification: Regional Winner at 2025casj",
            ]
        )
    }

}
