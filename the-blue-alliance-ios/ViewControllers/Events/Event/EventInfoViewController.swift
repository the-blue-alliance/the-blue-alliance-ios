import Foundation
import PureLayout
import TBAAPI
import UIKit

protocol EventInfoViewControllerDelegate: AnyObject {
    func showAlliances()
    func showAwards()
    func showDistrictPoints()
    func showInsights()
    func showPitMap()
    func showEvent(key: String, name: String?)
}

nonisolated private enum EventInfoSection: Int {
    case title
    case detail
    case webcast
    case link
}

nonisolated private enum EventInfoItem: Hashable {
    case title
    case webcast(Webcast)
    case pitMap
    case alliances
    case districtPoints
    case insights
    case awards
    case website
    case advancesTo(EventDivision)
}

class EventInfoViewController: TBATableViewController, Refreshable {

    private var state: EventState
    private let eventName: String?

    private lazy var dataSource: TableViewDataSource<EventInfoSection, EventInfoItem> =
        makeDataSource()

    weak var delegate: (any EventInfoViewControllerDelegate)?

    private var hasPitMap = false
    private var divisions = EventDivisionsViewModel()

    private lazy var divisionsButton: UIButton = {
        var configuration = UIButton.Configuration.tinted()
        configuration.baseBackgroundColor = UIColor.primaryBlue
        configuration.baseForegroundColor = UIColor.primaryBlue
        configuration.image = UIImage(systemName: "chevron.down")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 6
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .small

        let button = UIButton(configuration: configuration)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.showsMenuAsPrimaryAction = true
        return button
    }()

    private lazy var divisionsHeaderView: UIView = {
        let headerView = UIView(frame: CGRect(x: 0, y: 0, width: 0, height: 44))
        headerView.autoresizingMask = .flexibleWidth
        headerView.addSubview(divisionsButton)
        divisionsButton.autoPinEdge(toSuperviewMargin: .trailing)
        divisionsButton.autoAlignAxis(toSuperviewAxis: .horizontal)
        return headerView
    }()

    // MARK: - Init

    convenience init(eventKey: EventKey, name: String? = nil, dependencies: Dependencies) {
        self.init(state: .key(eventKey), eventName: name, dependencies: dependencies)
    }

    convenience init(event: Event, dependencies: Dependencies) {
        self.init(state: .event(event), eventName: nil, dependencies: dependencies)
    }

    private init(state: EventState, eventName: String?, dependencies: Dependencies) {
        self.state = state
        self.eventName = eventName

        super.init(style: .grouped, dependencies: dependencies)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        tableView.sectionFooterHeight = 0
        tableView.registerReusableCell(InfoTableViewCell.self)
        tableView.registerReusableCell(ReverseSubtitleTableViewCell.self)

        tableView.dataSource = dataSource

        updateEventInfo()
    }

    private func probePitMapIfNeeded() async {
        guard !hasPitMap else { return }
        guard let url = EventPitMapURL.url(eventKey: state.key) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        guard
            let (_, response) = try? await URLSession.shared.data(for: request),
            let http = response as? HTTPURLResponse,
            http.statusCode == 200
        else { return }
        hasPitMap = true
    }

    private func makeDataSource() -> TableViewDataSource<EventInfoSection, EventInfoItem> {
        let dataSource = TableViewDataSource<EventInfoSection, EventInfoItem>(
            tableView: tableView,
            cellProvider: { (tableView, indexPath, item) -> UITableViewCell? in
                switch item {
                case .title:
                    return self.tableView(tableView, titleCellForRowAt: indexPath)
                case .webcast(let webcast):
                    let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
                    let trimmedTitle = webcast.streamTitle?.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                    cell.textLabel?.text =
                        (trimmedTitle?.isEmpty == false ? trimmedTitle : nil)
                        ?? "Watch on \(webcast.displayName)"
                    cell.detailTextLabel?.text = webcast.subtitleString
                    cell.accessoryType = .disclosureIndicator
                    return cell
                case .pitMap:
                    let cell = self.tableView(tableView, detailCellForRowAtIndexPath: indexPath)
                    cell.textLabel?.text = "Pit Map"
                    return cell
                case .alliances:
                    let cell = self.tableView(tableView, detailCellForRowAtIndexPath: indexPath)
                    cell.textLabel?.text = "Alliances"
                    return cell
                case .districtPoints:
                    let cell = self.tableView(tableView, detailCellForRowAtIndexPath: indexPath)
                    cell.textLabel?.text =
                        self.state.event?.isRegional == true
                        ? "Regional Pool Points" : "District Points"
                    return cell
                case .insights:
                    let cell = self.tableView(tableView, detailCellForRowAtIndexPath: indexPath)
                    cell.textLabel?.text = "Insights"
                    return cell
                case .awards:
                    let cell = self.tableView(tableView, detailCellForRowAtIndexPath: indexPath)
                    cell.textLabel?.text = "Awards"
                    return cell
                case .website:
                    let cell = self.tableView(tableView, detailCellForRowAtIndexPath: indexPath)
                    cell.textLabel?.text = "View event's website"
                    return cell
                case .advancesTo(let parent):
                    let cell =
                        tableView.dequeueReusableCell(indexPath: indexPath)
                        as ReverseSubtitleTableViewCell
                    cell.titleLabel.text = "Winners advance to"
                    cell.subtitleLabel.text = parent.name
                    cell.selectionStyle = .default
                    cell.accessoryType = .disclosureIndicator
                    return cell
                }
            }
        )
        return dataSource
    }

    private func updateEventInfo() {
        var snapshot = dataSource.snapshot()
        snapshot.deleteAllItems()

        snapshot.appendSections([.title])
        var titleItems: [EventInfoItem] = [.title]
        if let parent = divisions.parent {
            titleItems.append(.advancesTo(parent))
        }
        if hasPitMap {
            titleItems.append(.pitMap)
        }
        snapshot.appendItems(titleItems, toSection: .title)

        if let event = state.event {
            let webcasts = event.webcasts
                .filter { $0.urlString != nil }
                .sorted { lhs, rhs in
                    switch (lhs.dateParsed, rhs.dateParsed) {
                    case let (l?, r?): return l < r
                    case (_?, nil): return true
                    case (nil, _?): return false
                    case (nil, nil): return lhs.channel < rhs.channel
                    }
                }
                .map { EventInfoItem.webcast($0) }
            if !webcasts.isEmpty, event.isHappeningThisWeek {
                snapshot.appendSections([.webcast])
                snapshot.appendItems(webcasts, toSection: .webcast)
            }
        }

        // Detail rows render even before the event loads so the view isn't
        // a single-row ghost during push. districtPoints is event-dependent
        // so it only appears once we know the event has a district or a
        // regional pool.
        var detailItems: [EventInfoItem] = [.alliances, .insights, .awards]
        if let event = state.event, event.district != nil || event.isRegionalPoolEvent {
            detailItems.insert(.districtPoints, at: 1)
        }
        snapshot.appendSections([.detail])
        snapshot.appendItems(detailItems, toSection: .detail)

        if state.event?.hasWebsite == true {
            snapshot.appendSections([.link])
            snapshot.appendItems([.website], toSection: .link)
        }

        updateDivisionsHeader()
        dataSource.applySnapshotUsingReloadData(snapshot)
    }

    private func updateDivisionsHeader() {
        guard let title = divisions.menuTitle, let menu = divisionsMenu() else {
            tableView.tableHeaderView = nil
            return
        }
        divisionsButton.configuration?.title = title
        divisionsButton.menu = menu
        if tableView.tableHeaderView !== divisionsHeaderView {
            tableView.tableHeaderView = divisionsHeaderView
        }
    }

    // MARK: - Table View Methods

    func tableView(_ tableView: UITableView, titleCellForRowAt indexPath: IndexPath)
        -> UITableViewCell
    {
        let cell = tableView.dequeueReusableCell(indexPath: indexPath) as InfoTableViewCell
        if let event = state.event {
            cell.viewModel = InfoCellViewModel(event: event)
        } else if let name = state.nameWithYear(eventName) {
            cell.viewModel = InfoCellViewModel(nameString: name, subtitleStrings: [])
        } else {
            cell.viewModel = InfoCellViewModel(nameString: state.key, subtitleStrings: [])
        }

        cell.accessoryType = .none
        cell.selectionStyle = .none

        return cell
    }

    func tableView(_ tableView: UITableView, detailCellForRowAtIndexPath indexPath: IndexPath)
        -> UITableViewCell
    {
        let cell = tableView.dequeueReusableCell(indexPath: indexPath) as BasicTableViewCell
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    // MARK: - Table View Delegate

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        guard let item = dataSource.itemIdentifier(for: indexPath) else {
            return
        }

        var urlString: String?
        switch item {
        case .alliances:
            delegate?.showAlliances()
        case .districtPoints:
            delegate?.showDistrictPoints()
        case .insights:
            delegate?.showInsights()
        case .awards:
            delegate?.showAwards()
        case .pitMap:
            delegate?.showPitMap()
        case .webcast(let webcast):
            urlString = webcast.urlString
        case .website:
            urlString = state.event?.website
        case .advancesTo(let parent):
            delegate?.showEvent(key: parent.key, name: parent.name)
        default:
            break
        }

        if let urlString, let url = URL(string: urlString), urlOpener.canOpenURL(url) {
            urlOpener.open(url)
        }
    }

    // MARK: - Refreshable

    var isDataSourceEmpty: Bool { state.event == nil }

    func refresh() {
        runRefresh { [weak self] in
            guard let self else { return }
            // Task handles instead of async let, see #996.
            let eventHandle = Task { try await self.api.event(key: self.state.key) }
            let probeHandle = Task { await self.probePitMapIfNeeded() }
            let event = try await eventHandle.value
            await probeHandle.value
            self.state = .event(event)
            self.updateEventInfo()

            self.divisions = await EventDivisionsViewModel.load(for: event, api: self.api)
            self.updateEventInfo()
        }
    }

    // MARK: - Divisions

    private func divisionsMenu() -> UIMenu? {
        guard !divisions.others.isEmpty else { return nil }
        return UIMenu(
            children: divisions.others.map { division in
                UIAction(title: division.shortName) { [weak self] _ in
                    self?.delegate?.showEvent(key: division.key, name: division.name)
                }
            }
        )
    }
}
