import Foundation
import MyTBAKit
import UIKit
import TBAAuth
import TBAUtils

protocol PushNotificationRouting: AnyObject {
    var rootViewController: UIViewController? { get set }
    func handleTap(_ payload: PushNotificationPayload)
    func performSilentRefresh(_ kind: PushNotificationPayload.SilentKind) async
}

final class PushNotificationRouter: PushNotificationRouting {

    private let dependencies: Dependencies
    weak var rootViewController: UIViewController?

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    // MARK: - Tap routing

    func handleTap(_ payload: PushNotificationPayload) {
        switch payload {
        case let .match(_, matchKey, _, teamKey):
            let matchVC = MatchViewController(
                matchKey: matchKey,
                teamKey: teamKey,
                dependencies: dependencies
            )
            present(matchVC, for: matchKey)
        case let .event(kind, eventKey, teamKey?):
            let teamAtEventVC = teamAtEventViewController(
                for: kind,
                eventKey: eventKey,
                teamKey: teamKey
            )
            present(teamAtEventVC, for: eventKey)
        case let .event(kind, eventKey, nil):
            present(eventViewController(for: kind, eventKey: eventKey), for: eventKey)
        case .silentRefresh(let kind):
            // Silent pushes shouldn't normally reach the tap path, but if one
            // ever does (e.g. server misroutes one as visible), still refresh.
            Task { await performSilentRefresh(kind) }
        case .unhandled(let typeKey):
            dependencies.reporter.log("Unhandled push notification tap: \(typeKey)")
        }
    }

    private func eventViewController(
        for kind: PushNotificationPayload.EventKind,
        eventKey: String
    ) -> UIViewController {
        switch kind {
        case .allianceSelection:
            return EventAlliancesContainerViewController(
                eventKey: eventKey,
                dependencies: dependencies
            )
        case .awards:
            return EventAwardsContainerViewController(
                eventKey: eventKey,
                dependencies: dependencies
            )
        case .scheduleUpdated, .levelStarting:
            let eventVC = EventViewController(eventKey: eventKey, dependencies: dependencies)
            eventVC.showTab(eventVC.matchesViewController)
            return eventVC
        }
    }

    private func teamAtEventViewController(
        for kind: PushNotificationPayload.EventKind,
        eventKey: String,
        teamKey: String
    ) -> TeamAtEventViewController {
        let teamAtEventVC = TeamAtEventViewController(
            teamKey: teamKey,
            eventKey: eventKey,
            dependencies: dependencies
        )
        switch kind {
        case .allianceSelection:
            teamAtEventVC.showTab(teamAtEventVC.summaryViewController)
        case .awards:
            teamAtEventVC.showTab(teamAtEventVC.awardsViewController)
        case .scheduleUpdated, .levelStarting:
            teamAtEventVC.showTab(teamAtEventVC.matchesViewController)
        }
        return teamAtEventVC
    }

    private func present(_ viewController: UIViewController, for key: String) {
        guard let presenter = topPresenter() else {
            dependencies.reporter.log("Push routing: no presenter for \(key)")
            return
        }
        let nav = UINavigationController(rootViewController: viewController)
        viewController.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .done,
            primaryAction: UIAction { [weak nav] _ in nav?.dismiss(animated: true) }
        )
        nav.modalPresentationStyle = .formSheet
        presenter.present(nav, animated: true)
    }

    // Walks the presented-VC chain so we present on top of any modal that's
    // already up (e.g. the user tapped a notification while a sheet was open).
    private func topPresenter() -> UIViewController? {
        var current = rootViewController
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }

    // MARK: - Silent refresh

    func performSilentRefresh(_ kind: PushNotificationPayload.SilentKind) async {
        do {
            switch kind {
            case .favorites:
                try await dependencies.myTBASession.refreshFavorites()
            case .subscriptions:
                try await dependencies.myTBASession.refreshSubscriptions()
            }
        } catch {
            dependencies.reporter.record(error)
        }
    }
}
