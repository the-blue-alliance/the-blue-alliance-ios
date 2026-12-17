import Foundation
import TBAAPI
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct DistrictsViewControllerTests {

    private static func district(_ abbreviation: String, year: Int) -> District {
        District(
            abbreviation: abbreviation,
            displayName: abbreviation.uppercased(),
            key: "\(year)\(abbreviation)",
            year: year,
            officialAdvancementCounts: .init(dcmp: 0, cmp: 0)
        )
    }

    private static func loadedRows(year: Int) async -> [String] {
        let api = MockTBAAPI()
        api.districtsByYear[year] = [district("ne", year: year), district("fim", year: year)]
        let controller = DistrictsViewController(year: year, dependencies: .mock(api: api))
        controller.loadViewIfNeeded()
        controller.refresh()

        let table: UITableView = controller.tableView
        for _ in 0..<200 where controller.isRefreshing {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return (0..<table.numberOfRows(inSection: 0)).compactMap {
            table.dataSource?.tableView(table, cellForRowAt: IndexPath(row: $0, section: 0))
                .accessibilityIdentifier
        }
    }

    @Test func regionalAdvancementIsTheFirstRowFrom2025() async {
        #expect(
            await Self.loadedRows(year: 2025) == [
                "district.regional", "district.2025fim", "district.2025ne",
            ]
        )
    }

    @Test func noRegionalAdvancementRowBefore2025() async {
        #expect(await Self.loadedRows(year: 2024) == ["district.2024fim", "district.2024ne"])
    }

}
