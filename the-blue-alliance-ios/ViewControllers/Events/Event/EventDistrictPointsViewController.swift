import Foundation
import MyTBAKit
import Photos
import TBAAPI
import UIKit
import TBAUtils

protocol EventDistrictPointsViewControllerDelegate: AnyObject {
    func teamSelected(teamKey: String)
}

nonisolated private struct TeamDistrictPointsRow: Hashable {
    let teamKey: String
    let total: Int
}

class EventDistrictPointsViewController: TBATableViewController, Refreshable {

    weak var delegate: (any EventDistrictPointsViewControllerDelegate)?

    private let eventKey: EventKey
    private let isRegional: Bool

    private lazy var dataSource: TableViewDataSource<String, TeamDistrictPointsRow> =
        makeDataSource()
    private var rows: [TeamDistrictPointsRow] = []
    private var teamsByKey: [String: TeamSimple] = [:]
    private var advancementByTeamKey: [TeamKey: RegionalAdvancement] = [:]

    // MARK: - Init

    init(eventKey: EventKey, isRegional: Bool, dependencies: Dependencies) {
        self.eventKey = eventKey
        self.isRegional = isRegional
        super.init(dependencies: dependencies)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.registerReusableCell(RankingTableViewCell.self)
        tableView.dataSource = dataSource
    }

    // MARK: UITableView Delegate

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let row = dataSource.itemIdentifier(for: indexPath) else { return }
        delegate?.teamSelected(teamKey: row.teamKey)
    }

    // MARK: Table View Data Source

    private func makeDataSource() -> TableViewDataSource<String, TeamDistrictPointsRow> {
        let dataSource = TableViewDataSource<String, TeamDistrictPointsRow>(tableView: tableView) {
            [weak self] tableView, indexPath, row in
            let cell = tableView.dequeueReusableCell(indexPath: indexPath) as RankingTableViewCell
            let team = self?.teamsByKey[row.teamKey]
            cell.viewModel = RankingCellViewModel(
                rank: "Rank \(indexPath.row + 1)",
                teamKey: row.teamKey,
                points: row.total,
                nickname: team?.displayNickname,
                status: self?.advancementByTeamKey[row.teamKey]?.statusText
            )
            return cell
        }
        dataSource.noDataDelegate = self
        return dataSource
    }

    private func apply(points: EventDistrictPoints?) {
        let sortedRows: [TeamDistrictPointsRow]
        if let dict = points?.points.additionalProperties {
            sortedRows =
                dict
                .map { TeamDistrictPointsRow(teamKey: $0.key, total: $0.value.total) }
                .sorted { $0.total > $1.total }
        } else {
            sortedRows = []
        }
        self.rows = sortedRows

        var snapshot = NSDiffableDataSourceSnapshot<String, TeamDistrictPointsRow>()
        snapshot.appendSections([""])
        snapshot.appendItems(sortedRows, toSection: "")
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool { rows.isEmpty }

    func refresh() {
        runRefresh { [weak self] in
            guard let self else { return }
            // Task handles instead of async let, see #996.
            let pointsHandle = Task {
                if self.isRegional {
                    return try await self.dependencies.api.regionalChampsPoolPoints(
                        key: self.eventKey
                    )
                }
                return try await self.dependencies.api.eventDistrictPoints(key: self.eventKey)
            }
            let teamsHandle = Task {
                try? await self.dependencies.api.eventTeamsSimple(key: self.eventKey)
            }
            let advancementHandle = Task { () -> [TeamKey: RegionalAdvancement]? in
                guard self.isRegional, let year = self.eventKey.year else { return nil }
                return try? await self.dependencies.api.regionalAdvancement(year: year)
            }

            let teams = await teamsHandle.value ?? []
            self.teamsByKey = Dictionary(uniqueKeysWithValues: teams.map { ($0.key, $0) })
            self.advancementByTeamKey = await advancementHandle.value ?? [:]

            let response = try await pointsHandle.value
            self.apply(points: response)
        }
    }

    var noDataText: String? {
        isRegional ? "No regional pool points for event" : "No district points for event"
    }
}
