import Foundation
import TBAAPI
import TBAUtils
import UIKit

class EventAlliancesContainerViewController: ContainerViewController {

    private var state: EventState

    let alliancesViewController: EventAlliancesViewController

    // MARK: - Init

    convenience init(eventKey: EventKey, dependencies: Dependencies) {
        self.init(state: .key(eventKey), dependencies: dependencies)
    }

    convenience init(event: Event, dependencies: Dependencies) {
        self.init(state: .event(event), dependencies: dependencies)
    }

    private init(state: EventState, dependencies: Dependencies) {
        self.state = state

        alliancesViewController = EventAlliancesViewController(
            eventKey: state.key,
            dependencies: dependencies
        )

        super.init(
            viewControllers: [alliancesViewController],
            navigationTitle: "Alliances",
            dependencies: dependencies
        )

        updateSubtitle()

        alliancesViewController.delegate = self
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        if state.event == nil {
            loadEvent()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Event Alliances: \(state.key)")
    }

    // MARK: - Private Methods

    private func updateSubtitle() {
        navigationSubtitle = state.event.map { "@ \($0.friendlyNameWithYear)" }
    }

    private func loadEvent() {
        Task {
            if let event = try? await api.event(key: state.key) {
                state = .event(event)
                updateSubtitle()
            }
        }
    }

}

extension EventAlliancesContainerViewController: EventAlliancesViewControllerDelegate {

    func teamSelected(teamKey: String) {
        let teamAtEventViewController = TeamAtEventViewController(
            teamKey: teamKey,
            eventKey: state.key,
            dependencies: dependencies
        )
        navigationController?.pushViewController(teamAtEventViewController, animated: true)
    }

}
