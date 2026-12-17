import Foundation
import TBAAPI
import TBAUtils
import UIKit

class RegionalAdvancementViewController: ContainerViewController {

    private let year: Int

    // MARK: - Init

    init(year: Int, dependencies: Dependencies) {
        self.year = year

        let regionalRankingsViewController = RegionalRankingsViewController(
            year: year,
            dependencies: dependencies
        )

        super.init(
            viewControllers: [regionalRankingsViewController],
            navigationTitle: "\(year) Regional Advancement",
            dependencies: dependencies
        )

        regionalRankingsViewController.delegate = self
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        dependencies.reporter.log("Regional Advancement: \(year)")
    }

}

extension RegionalAdvancementViewController: RegionalRankingsViewControllerDelegate {

    func regionalRankingSelected(_ ranking: RegionalRanking) {
        let regionalTeamSummaryViewController = RegionalTeamSummaryViewController(
            teamKey: ranking.teamKey,
            year: year,
            dependencies: dependencies
        )
        navigationController?.pushViewController(regionalTeamSummaryViewController, animated: true)
    }

}
