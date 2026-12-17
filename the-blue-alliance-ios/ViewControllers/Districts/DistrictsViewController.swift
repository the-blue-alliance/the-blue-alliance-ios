import Foundation
import TBAAPI
import UIKit

protocol DistrictsViewControllerDelegate: AnyObject {
    func districtSelected(_ district: District)
    func regionalAdvancementSelected()
}

nonisolated private enum DistrictsItem: Hashable {
    case regionalAdvancement
    case district(District)
}

class DistrictsViewController: TBATableViewController, Refreshable {

    weak var delegate: (any DistrictsViewControllerDelegate)?
    var year: Int {
        didSet {
            guard oldValue != year else { return }
            apply([])
            refresh()
        }
    }

    private var items: [DistrictsItem] = []
    private lazy var dataSource: TableViewDataSource<String, DistrictsItem> = makeDataSource()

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

        tableView.dataSource = dataSource
        apply([])
    }

    // MARK: UITableView Delegate

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .regionalAdvancement:
            delegate?.regionalAdvancementSelected()
        case .district(let district):
            delegate?.districtSelected(district)
        case nil:
            break
        }
    }

    // MARK: Table View Data Source

    private func makeDataSource() -> TableViewDataSource<String, DistrictsItem> {
        let dataSource = TableViewDataSource<String, DistrictsItem>(tableView: tableView) {
            tableView,
            indexPath,
            item in
            let cell = tableView.dequeueReusableCell(indexPath: indexPath) as BasicTableViewCell
            cell.accessoryType = .disclosureIndicator
            switch item {
            case .regionalAdvancement:
                cell.textLabel?.text = "Regional Advancement"
                cell.accessibilityIdentifier = "district.regional"
            case .district(let district):
                cell.textLabel?.text = district.displayName
                cell.accessibilityIdentifier = "district.\(district.key)"
            }
            return cell
        }
        dataSource.noDataDelegate = self
        return dataSource
    }

    private func apply(_ districts: [District]) {
        var items = districts.sorted { $0.displayName < $1.displayName }.map {
            DistrictsItem.district($0)
        }
        if year >= RegionalAdvancement.firstYear {
            items.insert(.regionalAdvancement, at: 0)
        }
        self.items = items

        var snapshot = NSDiffableDataSourceSnapshot<String, DistrictsItem>()
        snapshot.appendSections([""])
        snapshot.appendItems(items, toSection: "")
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool {
        items.isEmpty
    }

    func refresh() {
        runRefresh { [weak self] in
            guard let self else { return }
            let districts = try await self.dependencies.api.districtsByYear(self.year)
            guard !Task.isCancelled else { return }
            self.apply(districts)
        }
    }

    var noDataText: String? { "No districts for year" }
}
