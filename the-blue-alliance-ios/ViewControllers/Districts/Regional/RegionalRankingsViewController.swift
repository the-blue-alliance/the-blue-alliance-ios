import Foundation
import TBAAPI
import UIKit

protocol RegionalRankingsViewControllerDelegate: AnyObject {
    func regionalRankingSelected(_ ranking: RegionalRanking)
}

class RegionalRankingsViewController: TBATableViewController, Refreshable {

    weak var delegate: (any RegionalRankingsViewControllerDelegate)?

    private let year: Int

    private lazy var dataSource: TableViewDataSource<String, RegionalRanking> = makeDataSource()
    private var allRankings: [RegionalRanking] = []
    private var advancementByTeamKey: [TeamKey: RegionalAdvancement] = [:]
    private var nicknamesByTeamKey: [TeamKey: String] = [:]

    private lazy var searchBar: ListFilterSearchBar = ListFilterSearchBar { [weak self] in
        self?.applyRankings()
    }

    override var containerAccessoryView: UIView? {
        return searchBar
    }

    // MARK: - Init

    init(year: Int, dependencies: Dependencies) {
        self.year = year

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
        tableView.keyboardDismissMode = .onDrag
    }

    // MARK: UITableView Delegate

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard let ranking = dataSource.itemIdentifier(for: indexPath) else { return }
        delegate?.regionalRankingSelected(ranking)
    }

    // MARK: Table View Data Source

    private func makeDataSource() -> TableViewDataSource<String, RegionalRanking> {
        let dataSource = TableViewDataSource<String, RegionalRanking>(tableView: tableView) {
            [weak self] tableView, indexPath, ranking in
            let cell = tableView.dequeueReusableCell(indexPath: indexPath) as RankingTableViewCell
            cell.viewModel = RankingCellViewModel(
                rank: "Rank \(ranking.rank)",
                teamKey: ranking.teamKey,
                points: ranking.pointTotal,
                nickname: self?.nicknamesByTeamKey[ranking.teamKey],
                status: self?.advancementByTeamKey[ranking.teamKey]?.statusText
            )
            cell.accessibilityIdentifier = "ranking.\(ranking.teamKey)"
            return cell
        }
        dataSource.noDataDelegate = self
        return dataSource
    }

    private func applyRankings() {
        let query = searchBar.text?.lowercased() ?? ""
        let filtered: [RegionalRanking]
        if query.isEmpty {
            filtered = allRankings
        } else {
            filtered = allRankings.filter { ranking in
                let number = ranking.teamKey.trimPrefix.lowercased()
                return number.contains(query) || ranking.teamKey.lowercased().contains(query)
            }
        }
        let sorted = filtered.sorted { $0.rank < $1.rank }

        var snapshot = NSDiffableDataSourceSnapshot<String, RegionalRanking>()
        snapshot.appendSections([""])
        snapshot.appendItems(sorted, toSection: "")
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool { allRankings.isEmpty }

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
            // No endpoint lists a year's regional teams.
            let searchIndexHandle = Task {
                try? await self.dependencies.api.getSearchIndex()
            }

            self.advancementByTeamKey = await advancementHandle.value ?? [:]
            let teams = await searchIndexHandle.value?.teams ?? []
            self.nicknamesByTeamKey = Dictionary(
                teams.filter { !$0.nickname.isEmpty }.map { ($0.key, $0.nickname) },
                uniquingKeysWith: { first, _ in first }
            )
            self.allRankings = try await rankingsHandle.value ?? []
            self.applyRankings()
        }
    }

    var noDataText: String? { "No regional rankings for year" }
}
