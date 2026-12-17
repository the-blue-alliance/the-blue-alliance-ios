import Foundation
import TBAAPI
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct TeamInfoViewControllerTests {

    private static let playedEvent = DistrictRanking.EventPointsPayloadPayload(
        districtCmp: false,
        total: 85,
        alliancePoints: 16,
        elimPoints: 30,
        awardPoints: 5,
        eventKey: "2025mimil",
        qualPoints: 34
    )

    private static let playedRegional = RegionalRanking.EventPointsPayloadPayload(
        total: 72,
        alliancePoints: 16,
        elimPoints: 20,
        awardPoints: 5,
        eventKey: "2025casj",
        qualPoints: 31
    )

    private static func makeAPI() -> MockTBAAPI {
        let api = MockTBAAPI()
        api.teamsByKey["frc7332"] = Team(
            key: "frc7332",
            teamNumber: 7332,
            nickname: "",
            name: ""
        )
        return api
    }

    private static func districtAPI(
        eventPoints: [DistrictRanking.EventPointsPayloadPayload] = [playedEvent]
    ) -> MockTBAAPI {
        let api = makeAPI()
        api.districtsByTeamKey["frc7332"] = [
            District(
                abbreviation: "fim",
                displayName: "FIRST in Michigan",
                key: "2025fim",
                year: 2025,
                officialAdvancementCounts: .init(dcmp: 0, cmp: 0)
            )
        ]
        api.rankingsByDistrictKey["2025fim"] = [
            DistrictRanking(
                teamKey: "frc7332",
                rank: 12,
                rookieBonus: 0,
                pointTotal: eventPoints.reduce(0) { $0 + $1.total },
                eventPoints: eventPoints
            )
        ]
        return api
    }

    private static func regionalAPI(
        eventPoints: [RegionalRanking.EventPointsPayloadPayload] = [playedRegional]
    ) -> MockTBAAPI {
        let api = makeAPI()
        api.districtsByTeamKey["frc7332"] = []
        api.regionalRankingsByYear[2025] = [
            RegionalRanking(
                teamKey: "frc7332",
                rank: 3,
                rookieBonus: 0,
                singleEventBonus: 0,
                pointTotal: eventPoints.reduce(0) { $0 + $1.total },
                eventPoints: eventPoints,
                adjustments: 0
            )
        ]
        api.regionalAdvancementByYear[2025] = [
            "frc7332": RegionalAdvancement(
                cmp: true,
                cmpStatus: .poolQualified,
                qualifyingPoolWeek: 2
            )
        ]
        return api
    }

    private static func loadedRows(year: Int, api: MockTBAAPI) async -> [String] {
        let controller = TeamInfoViewController(
            teamKey: "frc7332",
            year: year,
            dependencies: .mock(api: api)
        )
        controller.loadViewIfNeeded()
        controller.refresh()
        for _ in 0..<200 where controller.isRefreshing {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let table: UITableView = controller.tableView
        return (0..<table.numberOfSections).flatMap { section in
            (0..<table.numberOfRows(inSection: section)).compactMap { row in
                let cell = table.dataSource?.tableView(
                    table,
                    cellForRowAt: IndexPath(row: row, section: section)
                )
                guard let cell = cell as? ReverseSubtitleTableViewCell else { return nil }
                return "\(cell.titleLabel.text ?? ""): \(cell.subtitleLabel.text ?? "")"
            }
        }
    }

    @Test func showsTheDistrictRankingForTheSelectedYear() async {
        #expect(
            await Self.loadedRows(year: 2025, api: Self.districtAPI())
                == ["FIRST in Michigan District: Rank 12 · 85 Points"]
        )
    }

    @Test func noDistrictRowBeforeTheTeamHasPlayed() async {
        #expect(await Self.loadedRows(year: 2025, api: Self.districtAPI(eventPoints: [])).isEmpty)
    }

    @Test func noDistrictRowForAYearOutsideADistrict() async {
        #expect(await Self.loadedRows(year: 2024, api: Self.districtAPI()).isEmpty)
    }

    @Test func showsTheRegionalPoolRankAndChampionshipStatus() async {
        #expect(
            await Self.loadedRows(year: 2025, api: Self.regionalAPI())
                == ["Regional Pool: Rank 3 · 72 Points", "Championship Qualification: Week 2 Pool"]
        )
    }

    @Test func noRegionalPoolRowsBeforeTheTeamHasPlayed() async {
        #expect(await Self.loadedRows(year: 2025, api: Self.regionalAPI(eventPoints: [])).isEmpty)
    }

}
