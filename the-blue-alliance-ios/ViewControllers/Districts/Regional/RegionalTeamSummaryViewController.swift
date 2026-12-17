import Foundation
import TBAAPI
import TBAUtils
import UIKit

nonisolated private enum SummaryRow: Hashable {
    case rank(Int)
    case championship(String)
    case eventPoints(RegionalRanking.EventPointsPayloadPayload)
    case singleEventBonus(Int)
    case rookieBonus(Int)
    case totalPoints(Int)
}

class RegionalTeamSummaryViewController: TBATableViewController, Refreshable {

    private let teamKey: TeamKey
    private let year: Int
    private var ranking: RegionalRanking?
    private var advancement: RegionalAdvancement?
    private var eventsByKey: [EventKey: Event] = [:]
    private lazy var dataSource: TableViewDataSource<String, SummaryRow> = makeDataSource()

    // MARK: Init

    init(teamKey: TeamKey, year: Int, dependencies: Dependencies) {
        self.teamKey = teamKey
        self.year = year

        super.init(dependencies: dependencies)

        navigationItem.title = "Team \(teamKey.trimPrefix)"
        navigationItem.subtitle = "@ \(year) Regional Pool"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage.teamIcon,
            primaryAction: UIAction { [weak self] _ in self?.pushTeam() }
        )
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.registerReusableCell(ReverseSubtitleTableViewCell.self)
        tableView.dataSource = dataSource
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Team@Regional Pool: Year \(year) | Team \(teamKey)")
    }

    // MARK: - Table view data source

    private func makeDataSource() -> TableViewDataSource<String, SummaryRow> {
        let dataSource = TableViewDataSource<String, SummaryRow>(tableView: tableView) {
            [weak self] tableView, indexPath, row in
            let cell =
                tableView.dequeueReusableCell(indexPath: indexPath) as ReverseSubtitleTableViewCell
            cell.selectionStyle = .none
            cell.accessoryType = .none
            switch row {
            case .rank(let rank):
                cell.titleLabel.text = "Regional Pool Rank"
                cell.subtitleLabel.text = "\(rank)\(rank.suffix)"
            case .championship(let status):
                cell.titleLabel.text = "Championship"
                cell.subtitleLabel.text = status
            case .eventPoints(let points):
                cell.titleLabel.text =
                    self?.eventsByKey[points.eventKey]?.safeShortName ?? points.eventKey
                cell.subtitleLabel.text = "\(points.total) Points"
                cell.selectionStyle = .default
                cell.accessoryType = .disclosureIndicator
            case .singleEventBonus(let points):
                cell.titleLabel.text = "Single Event Bonus"
                cell.subtitleLabel.text = "\(points) Points"
            case .rookieBonus(let points):
                cell.titleLabel.text = "Rookie Bonus"
                cell.subtitleLabel.text = "\(points) Points"
            case .totalPoints(let total):
                cell.titleLabel.text = "Total Points"
                cell.subtitleLabel.text = "\(total) Points"
            }
            return cell
        }
        dataSource.noDataDelegate = self
        return dataSource
    }

    private func applyRanking() {
        var rows: [SummaryRow] = []
        if let ranking {
            rows.append(.rank(ranking.rank))
            if let status = advancement?.statusText {
                rows.append(.championship(status))
            }
            rows += (ranking.eventPoints ?? []).map { .eventPoints($0) }
            if let bonus = ranking.singleEventBonus, bonus > 0 {
                rows.append(.singleEventBonus(bonus))
            }
            if let bonus = ranking.rookieBonus, bonus > 0 {
                rows.append(.rookieBonus(bonus))
            }
            rows.append(.totalPoints(ranking.pointTotal))
        }

        var snapshot = NSDiffableDataSourceSnapshot<String, SummaryRow>()
        snapshot.appendSections([""])
        snapshot.appendItems(rows, toSection: "")
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if case .eventPoints(let points) = dataSource.itemIdentifier(for: indexPath) {
            let teamAtEventViewController = TeamAtEventViewController(
                teamKey: teamKey,
                eventKey: points.eventKey,
                dependencies: dependencies
            )
            navigationController?.pushViewController(teamAtEventViewController, animated: true)
        }
    }

    private func pushTeam() {
        let teamViewController = TeamViewController(
            teamKey: teamKey,
            year: year,
            dependencies: dependencies
        )
        navigationController?.pushViewController(teamViewController, animated: true)
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool {
        ranking == nil
    }

    func refresh() {
        runRefresh { [weak self] in
            guard let self else { return }
            // Task handles instead of async let, see #996.
            let rankingsHandle = Task {
                try await self.dependencies.api.regionalRankings(year: self.year)
            }
            let advancementHandle = Task {
                try? await self.dependencies.api.regionalAdvancement(year: self.year)
            }
            let eventsHandle = Task {
                try? await self.dependencies.api.teamEventsByYear(
                    key: self.teamKey,
                    year: self.year
                )
            }

            let events = await eventsHandle.value ?? []
            self.eventsByKey = Dictionary(uniqueKeysWithValues: events.map { ($0.key, $0) })
            self.advancement = await advancementHandle.value?[self.teamKey]

            let rankings = try await rankingsHandle.value
            self.ranking = rankings?.first { $0.teamKey == self.teamKey }
            self.applyRanking()
        }
    }

    var noDataText: String? {
        "No regional pool points for team"
    }
}
