import Foundation
import TBAAPI
import UIKit

protocol RegionalTeamSummaryViewControllerDelegate: AnyObject {
    func eventSelected(eventKey: EventKey)
}

nonisolated private enum SummaryRow: Hashable {
    case rank(Int)
    case eventPoints(RegionalRanking.EventPointsPayloadPayload)
    case singleEventBonus(Int)
    case rookieBonus(Int)
    case adjustments(Int)
    case totalPoints(Int)
    case championship(status: String, eventKey: EventKey?)
}

class RegionalTeamSummaryViewController: TBATableViewController, Refreshable {

    private let teamKey: TeamKey
    private let year: Int
    private var ranking: RegionalRanking?
    private var advancement: RegionalAdvancement?
    private var eventsByKey: [EventKey: Event] = [:]
    private lazy var dataSource: TableViewDataSource<String, SummaryRow> = makeDataSource()

    weak var delegate: (any RegionalTeamSummaryViewControllerDelegate)?

    // MARK: Init

    init(teamKey: TeamKey, year: Int, dependencies: Dependencies) {
        self.teamKey = teamKey
        self.year = year

        super.init(dependencies: dependencies)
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
            case .championship(let status, let eventKey):
                cell.titleLabel.text = "Championship Qualification"
                cell.subtitleLabel.text = status
                if let eventKey {
                    let eventName = self?.eventsByKey[eventKey]?.safeShortName ?? eventKey
                    cell.subtitleLabel.text = "\(status) at \(eventName)"
                    cell.selectionStyle = .default
                    cell.accessoryType = .disclosureIndicator
                }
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
            case .adjustments(let points):
                cell.titleLabel.text = "Adjustments"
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
            rows += ranking.eventPoints.map { .eventPoints($0) }
            if ranking.singleEventBonus > 0 {
                rows.append(.singleEventBonus(ranking.singleEventBonus))
            }
            if ranking.rookieBonus > 0 {
                rows.append(.rookieBonus(ranking.rookieBonus))
            }
            if ranking.adjustments != 0 {
                rows.append(.adjustments(ranking.adjustments))
            }
            rows.append(.totalPoints(ranking.pointTotal))
            if let advancement, let status = advancement.statusText {
                let eventKey =
                    advancement.cmpStatus == .eventQualified ? advancement.qualifyingEvent : nil
                rows.append(.championship(status: status, eventKey: eventKey))
            }
        }

        var snapshot = NSDiffableDataSourceSnapshot<String, SummaryRow>()
        snapshot.appendSections([""])
        snapshot.appendItems(rows, toSection: "")
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch dataSource.itemIdentifier(for: indexPath) {
        case .eventPoints(let points):
            delegate?.eventSelected(eventKey: points.eventKey)
        case .championship(_, let eventKey?):
            delegate?.eventSelected(eventKey: eventKey)
        default:
            break
        }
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
