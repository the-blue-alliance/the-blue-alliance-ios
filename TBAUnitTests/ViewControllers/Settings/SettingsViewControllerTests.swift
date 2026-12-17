import Foundation
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct SettingsViewControllerTests {

    @Test func appIconsFollowTheBuildSettingOrder() throws {
        let settings = SettingsViewController(
            pushService: MockPushService(),
            dependencies: Dependencies.mock()
        )
        let window = UIWindow.makeForTesting()
        window.rootViewController = settings
        window.makeKeyAndVisible()
        settings.loadViewIfNeeded()
        let tableView = try #require(settings.tableView)
        let section = try #require(
            (0..<tableView.numberOfSections).first {
                settings.tableView(tableView, titleForHeaderInSection: $0) == "App Icon"
            }
        )
        let names = (0..<settings.tableView(tableView, numberOfRowsInSection: section)).map {
            let cell = settings.tableView(
                tableView,
                cellForRowAt: IndexPath(row: $0, section: section)
            )
            return (cell as? IconTableViewCell)?.viewModel?.name
        }
        #expect(names == ["The Blue Alliance", "Canopy", "Kickoff", "Champs", "Offseason"])
    }

    @Test func privacyPolicyOpensTheWebsite() throws {
        let dependencies = Dependencies.mock()
        let settings = SettingsViewController(
            pushService: MockPushService(),
            dependencies: dependencies
        )
        settings.loadViewIfNeeded()
        let tableView = try #require(settings.tableView)
        let section = try #require(
            (0..<tableView.numberOfSections).first {
                settings.tableView(tableView, titleForHeaderInSection: $0) == "Privacy"
            }
        )
        let row = try #require(
            (0..<settings.tableView(tableView, numberOfRowsInSection: section)).first {
                let cell = settings.tableView(
                    tableView,
                    cellForRowAt: IndexPath(row: $0, section: section)
                )
                return cell.textLabel?.text == "Privacy Policy"
            }
        )

        settings.tableView(tableView, didSelectRowAt: IndexPath(row: row, section: section))

        let opened = (dependencies.urlOpener as! MockURLOpener).opened
        #expect(opened.map(\.absoluteString) == ["https://www.thebluealliance.com/privacy"])
    }

    @Test(arguments: [true, false])
    func troubleshootNotificationsNeedsSignIn(isSignedIn: Bool) throws {
        let dependencies = Dependencies.mock()
        (dependencies.authService as! MockAuthService).isSignedIn = isSignedIn
        let settings = SettingsViewController(
            pushService: MockPushService(),
            dependencies: dependencies
        )
        settings.loadViewIfNeeded()
        let tableView = try #require(settings.tableView)
        let debug = settings.numberOfSections(in: tableView) - 1

        #expect(
            settings.tableView(tableView, numberOfRowsInSection: debug) == (isSignedIn ? 1 : 0)
        )
        #expect(settings.tableView(tableView, titleForFooterInSection: debug) != nil)
    }

}
