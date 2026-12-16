import Foundation
import MyTBAKit
import Photos
import TBAAPI
import UIKit
import TBAUtils

nonisolated private struct AllianceRow: Hashable {
    let number: Int
    let alliance: EliminationAlliance
}

class EventAlliancesViewController: TBATableViewController, Refreshable {

    private var state: EventState
    private var eventKey: EventKey { state.key }
    private var alliances: [EliminationAlliance] = []
    private lazy var dataSource: TableViewDataSource<String, AllianceRow> = makeDataSource()

    // MARK: - Init

    convenience init(eventKey: EventKey, dependencies: Dependencies) {
        self.init(state: .key(eventKey), dependencies: dependencies)
    }

    convenience init(event: Event, dependencies: Dependencies) {
        self.init(state: .event(event), dependencies: dependencies)
    }

    private init(state: EventState, dependencies: Dependencies) {
        self.state = state
        super.init(dependencies: dependencies)

        updateTitles()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.registerReusableCell(EventAllianceTableViewCell.self)
        // Override automatic rowHeight - these will be smaller than 44 by default, and we want to open them up
        tableView.rowHeight = 44
        tableView.dataSource = dataSource

        if state.event == nil {
            loadEvent()
        }
    }

    private func updateTitles() {
        navigationItem.title = "Alliances"
        navigationItem.subtitle = state.event.map { "@ \($0.friendlyNameWithYear)" }
    }

    private func loadEvent() {
        Task {
            if let event = try? await api.event(key: eventKey) {
                state = .event(event)
                updateTitles()
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Event Alliances: \(eventKey)")
    }

    func teamSelected(teamKey: String) {
        let teamAtEventViewController = TeamAtEventViewController(
            teamKey: teamKey,
            eventKey: eventKey,
            dependencies: dependencies
        )
        navigationController?.pushViewController(teamAtEventViewController, animated: true)
    }

    // MARK: Table View Data Source

    private func makeDataSource() -> TableViewDataSource<String, AllianceRow> {
        let dataSource = TableViewDataSource<String, AllianceRow>(tableView: tableView) {
            [weak self] tableView, indexPath, row in
            let cell =
                tableView.dequeueReusableCell(indexPath: indexPath) as EventAllianceTableViewCell
            cell.viewModel = EventAllianceCellViewModel(
                alliance: row.alliance,
                allianceNumber: row.number
            )
            cell.teamKeySelected = { [weak self] (teamKey) in
                self?.teamSelected(teamKey: teamKey)
            }
            return cell
        }
        dataSource.noDataDelegate = self
        return dataSource
    }

    private func applyAlliances(_ alliances: [EliminationAlliance]) {
        self.alliances = alliances

        var snapshot = NSDiffableDataSourceSnapshot<String, AllianceRow>()
        snapshot.appendSections([""])
        snapshot.appendItems(
            alliances.enumerated().map { AllianceRow(number: $0.offset + 1, alliance: $0.element) },
            toSection: ""
        )
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool { alliances.isEmpty }

    func refresh() {
        runRefresh { [weak self] in
            guard let self else { return }
            let alliances = try await self.dependencies.api.eventAlliances(key: self.eventKey)
            self.applyAlliances(alliances ?? [])
        }
    }

    var noDataText: String? { "No alliances for event" }
}
