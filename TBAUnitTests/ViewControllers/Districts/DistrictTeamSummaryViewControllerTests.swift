import Foundation
import TBAAPI
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct DistrictTeamSummaryViewControllerTests {

    private static func rows(
        rookieBonus: Int = 0,
        otherBonus: Int? = nil,
        adjustments: Int? = nil
    ) -> [String] {
        let event = DistrictRanking.EventPointsPayloadPayload(
            districtCmp: false,
            total: 85,
            alliancePoints: 16,
            elimPoints: 30,
            awardPoints: 5,
            eventKey: "2025mimil",
            qualPoints: 34
        )
        var ranking = DistrictRanking(
            teamKey: "frc7332",
            rank: 12,
            rookieBonus: rookieBonus,
            pointTotal: event.total + rookieBonus + (otherBonus ?? 0) + (adjustments ?? 0),
            eventPoints: [event]
        )
        ranking.otherBonus = otherBonus
        ranking.adjustments = adjustments

        let controller = DistrictTeamSummaryViewController(
            ranking: ranking,
            districtKey: "2025fim",
            dependencies: .mock()
        )
        controller.loadViewIfNeeded()

        let table: UITableView = controller.tableView
        return (0..<table.numberOfRows(inSection: 0)).compactMap { row in
            let cell = table.dataSource?.tableView(
                table,
                cellForRowAt: IndexPath(row: row, section: 0)
            )
            guard let cell = cell as? ReverseSubtitleTableViewCell else { return nil }
            return "\(cell.titleLabel.text ?? ""): \(cell.subtitleLabel.text ?? "")"
        }
    }

    @Test func everythingInTheTotalIsListed() {
        #expect(
            Self.rows(rookieBonus: 10, otherBonus: 2, adjustments: -3) == [
                "District Rank: 12th",
                "2025mimil: 85 Points",
                "Rookie Bonus: 10 Points",
                "Other Bonus: 2 Points",
                "Adjustments: -3 Points",
                "Total Points: 94 Points",
            ]
        )
    }

    @Test func bonusesATeamDoesNotHaveAreLeftOut() {
        #expect(
            Self.rows(adjustments: 0) == [
                "District Rank: 12th",
                "2025mimil: 85 Points",
                "Total Points: 85 Points",
            ]
        )
    }

}
