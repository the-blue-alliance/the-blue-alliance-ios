import Foundation
import TBAAPI
import UIKit

protocol TeamInfoViewControllerDelegate: AnyObject {
    func districtRankingSelected(_ ranking: DistrictRanking, district: District)
}

nonisolated private enum TeamInfoSection: Int {
    case info
    case district
}

nonisolated private enum TeamInfoItem {
    case location
    case rookieYear
    case sponsors
    case districtRanking
}

class TeamInfoViewController: TBATableViewController, Refreshable {

    weak var delegate: (any TeamInfoViewControllerDelegate)?

    private var state: TeamState
    var year: Int? {
        didSet {
            guard oldValue != year else { return }
            districtStanding = nil
            updateTeamInfo()
            refresh()
        }
    }
    private var districtStanding: (district: District, ranking: DistrictRanking)?

    private lazy var dataSource: TableViewDataSource<TeamInfoSection, TeamInfoItem> =
        makeDataSource()

    private var sponsorsExpanded: Bool = false

    // MARK: - Init

    convenience init(teamKey: String, year: Int?, dependencies: Dependencies) {
        self.init(state: .key(teamKey), year: year, dependencies: dependencies)
    }

    convenience init(team: Team, year: Int?, dependencies: Dependencies) {
        self.init(state: .team(team), year: year, dependencies: dependencies)
    }

    private init(state: TeamState, year: Int?, dependencies: Dependencies) {
        self.state = state
        self.year = year

        super.init(style: .grouped, dependencies: dependencies)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.sectionFooterHeight = 0
        tableView.registerReusableCell(ReverseSubtitleTableViewCell.self)

        tableView.dataSource = dataSource

        updateTeamInfo()
    }

    // MARK: - Private Methods

    private func makeDataSource() -> TableViewDataSource<TeamInfoSection, TeamInfoItem> {
        let dataSource = TableViewDataSource<TeamInfoSection, TeamInfoItem>(
            tableView: tableView,
            cellProvider: { [weak self] (tableView, indexPath, item) -> UITableViewCell? in
                guard let self = self else { return nil }
                switch item {
                case .location:
                    return self.tableView(tableView, locationCellForRowAt: indexPath)
                case .rookieYear:
                    return self.tableView(tableView, rookieYearCellForRowAt: indexPath)
                case .sponsors:
                    return self.tableView(tableView, sponsorCellForRowAt: indexPath)
                case .districtRanking:
                    return self.tableView(tableView, districtRankingCellForRowAt: indexPath)
                }
            }
        )
        return dataSource
    }

    private func updateTeamInfo() {
        var snapshot = dataSource.snapshot()
        snapshot.deleteAllItems()

        guard let team = state.team else {
            dataSource.applySnapshotUsingReloadData(snapshot)
            return
        }

        // Info
        var infoItems: [TeamInfoItem] = []
        if team.locationString != nil {
            infoItems.append(.location)
        }
        if !team.name.isEmpty {
            infoItems.append(.rookieYear)
            infoItems.append(.sponsors)
        }
        if !infoItems.isEmpty {
            snapshot.appendSections([.info])
            snapshot.appendItems(infoItems, toSection: .info)
        }

        // District
        if districtStanding != nil {
            snapshot.appendSections([.district])
            snapshot.appendItems([.districtRanking], toSection: .district)
        }

        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    private func reloadSponsors() {
        var snapshot = dataSource.snapshot()
        snapshot.reloadItems([.sponsors])
        dataSource.apply(snapshot, animatingDifferences: true)
    }

    // MARK: - Table View Methods

    private func tableView(_ tableView: UITableView, locationCellForRowAt indexPath: IndexPath)
        -> UITableViewCell
    {
        let cell =
            tableView.dequeueReusableCell(indexPath: indexPath) as ReverseSubtitleTableViewCell
        cell.titleLabel?.text = "Location"
        cell.subtitleLabel?.text = state.team?.locationString
        cell.accessoryType = .none
        cell.selectionStyle = .none
        return cell
    }

    private func tableView(_ tableView: UITableView, rookieYearCellForRowAt indexPath: IndexPath)
        -> UITableViewCell
    {
        let cell =
            tableView.dequeueReusableCell(indexPath: indexPath) as ReverseSubtitleTableViewCell
        cell.titleLabel?.text = "Rookie Year"
        cell.subtitleLabel?.text = state.team?.rookieYear.map(String.init) ?? ""
        cell.accessoryType = .none
        cell.selectionStyle = .none
        return cell
    }

    private func tableView(
        _ tableView: UITableView,
        districtRankingCellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell =
            tableView.dequeueReusableCell(indexPath: indexPath) as ReverseSubtitleTableViewCell
        if let districtStanding {
            cell.titleLabel?.text = "\(districtStanding.district.displayName) District"
            cell.subtitleLabel?.text =
                "Rank \(districtStanding.ranking.rank) · \(districtStanding.ranking.pointTotal) Points"
        }
        cell.accessoryType = .disclosureIndicator
        cell.selectionStyle = .default
        return cell
    }

    private func tableView(_ tableView: UITableView, sponsorCellForRowAt indexPath: IndexPath)
        -> UITableViewCell
    {
        let cell = tableView.dequeueReusableCell(indexPath: indexPath) as BasicTableViewCell

        cell.textLabel?.text = state.team?.name
        cell.textLabel?.textColor = UIColor.secondaryLabel

        if sponsorsExpanded {
            cell.textLabel?.numberOfLines = 0
            cell.accessoryType = .none
            cell.selectionStyle = .none
        } else {
            cell.textLabel?.numberOfLines = 3
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
        }

        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        guard let item = dataSource.itemIdentifier(for: indexPath) else {
            return
        }

        switch item {
        case .sponsors:
            sponsorsExpanded = true
            reloadSponsors()
        case .districtRanking:
            if let districtStanding {
                delegate?.districtRankingSelected(
                    districtStanding.ranking,
                    district: districtStanding.district
                )
            }
        default:
            break
        }
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool { state.team == nil }

    func refresh() {
        runRefresh { [weak self] in
            guard let self else { return }
            // Task handles instead of async let, see #996.
            let teamHandle = Task { try await self.api.team(key: self.state.key) }
            let districtHandle = Task { await self.loadDistrictRanking() }

            self.state = .team(try await teamHandle.value)
            await districtHandle.value
            self.updateTeamInfo()
        }
    }

    private func loadDistrictRanking() async {
        guard let year else { return }
        let districts = try? await api.teamDistricts(key: state.key)
        guard let district = districts?.first(where: { $0.year == year }) else { return }
        let rankings = try? await api.districtRankings(key: district.key)
        // Rankings list every district team before its first event, at 0 points.
        guard self.year == year,
            let ranking = rankings?.first(where: { $0.teamKey == state.key }),
            !ranking.eventPoints.isEmpty
        else { return }
        districtStanding = (district, ranking)
    }
}
