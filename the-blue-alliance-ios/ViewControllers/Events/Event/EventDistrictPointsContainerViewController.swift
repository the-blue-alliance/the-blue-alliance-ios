import Foundation
import TBAAPI
import TBAUtils
import UIKit

class EventDistrictPointsContainerViewController: ContainerViewController {

    private let event: Event

    let districtPointsViewController: EventDistrictPointsViewController

    // MARK: - Init

    init(event: Event, dependencies: Dependencies) {
        self.event = event

        districtPointsViewController = EventDistrictPointsViewController(
            eventKey: event.key,
            dependencies: dependencies
        )

        super.init(
            viewControllers: [districtPointsViewController],
            navigationTitle: "District Points",
            navigationSubtitle: "@ \(event.friendlyNameWithYear)",
            dependencies: dependencies
        )

        districtPointsViewController.delegate = self
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Event District Points: \(event.key)")
    }

}

extension EventDistrictPointsContainerViewController: EventDistrictPointsViewControllerDelegate {

    func teamSelected(teamKey: String) {
        let teamAtEventViewController = TeamAtEventViewController(
            teamKey: teamKey,
            eventKey: event.key,
            dependencies: dependencies
        )
        navigationController?.pushViewController(teamAtEventViewController, animated: true)
    }

}
