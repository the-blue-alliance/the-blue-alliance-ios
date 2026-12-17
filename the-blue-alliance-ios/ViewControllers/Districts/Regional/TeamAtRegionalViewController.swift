import Foundation
import TBAAPI
import TBAUtils
import UIKit

class TeamAtRegionalViewController: ContainerViewController {

    private let teamKey: TeamKey
    private let year: Int

    let regionalTeamSummaryViewController: RegionalTeamSummaryViewController

    // MARK: Init

    init(teamKey: TeamKey, year: Int, dependencies: Dependencies) {
        self.teamKey = teamKey
        self.year = year

        regionalTeamSummaryViewController = RegionalTeamSummaryViewController(
            teamKey: teamKey,
            year: year,
            dependencies: dependencies
        )

        super.init(
            viewControllers: [regionalTeamSummaryViewController],
            navigationTitle: "Team \(teamKey.trimPrefix)",
            navigationSubtitle: "@ \(year) Regional Pool",
            dependencies: dependencies
        )

        rightBarButtonItems = [
            UIBarButtonItem(
                image: UIImage.teamIcon,
                primaryAction: UIAction { [weak self] _ in self?.pushTeam() }
            )
        ]

        regionalTeamSummaryViewController.delegate = self
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Team@Regional Pool: Year \(year) | Team \(teamKey)")
    }

    // MARK: - Private Methods

    private func pushTeam() {
        let teamViewController = TeamViewController(
            teamKey: teamKey,
            year: year,
            dependencies: dependencies
        )
        navigationController?.pushViewController(teamViewController, animated: true)
    }

}

extension TeamAtRegionalViewController: RegionalTeamSummaryViewControllerDelegate {

    func eventPointsSelected(eventKey: EventKey) {
        let teamAtEventViewController = TeamAtEventViewController(
            teamKey: teamKey,
            eventKey: eventKey,
            dependencies: dependencies
        )
        navigationController?.pushViewController(teamAtEventViewController, animated: true)
    }

}
