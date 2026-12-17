import Foundation
import MyTBAKit
import TBAAuth
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct MyTBASessionServiceTests {

    private struct Harness {
        let callLog: CallLog
        let authService: MockAuthService
        let myTBA: MockSessionMyTBA
        let pushService: MockPushService
        let reporter: MockReporter
        let stores: MyTBAStores
        let service: MyTBASessionService
        let directory: URL
    }

    private static func makeHarness(
        applicationState: UIApplication.State = .active
    ) -> Harness {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let callLog = CallLog()
        let authService = MockAuthService(callLog: callLog)
        let myTBA = MockSessionMyTBA(callLog: callLog)
        let pushService = MockPushService(callLog: callLog)
        let reporter = MockReporter()
        let stores = MyTBAStores(
            favorites: FavoritesStore(
                fileURL: directory.appendingPathComponent("favorites.json")
            ),
            subscriptions: SubscriptionsStore(
                fileURL: directory.appendingPathComponent("subscriptions.json")
            )
        )
        return Harness(
            callLog: callLog,
            authService: authService,
            myTBA: myTBA,
            pushService: pushService,
            reporter: reporter,
            stores: stores,
            service: MyTBASessionService(
                authService: authService,
                myTBA: myTBA,
                myTBAStores: stores,
                pushService: pushService,
                reporter: reporter,
                applicationState: { applicationState }
            ),
            directory: directory
        )
    }

    private static func seedStores(_ harness: Harness) {
        harness.stores.favorites.upsert(
            MyTBAFavorite(modelKey: "frc2337", modelType: .team)
        )
        harness.stores.subscriptions.upsert(
            MyTBASubscription(
                modelKey: "frc2337",
                modelType: .team,
                notifications: [.upcomingMatch]
            )
        )
    }

    // MARK: - Sign in

    @Test func signInRequestsPushAuthorizationForGoogle() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }

        try await harness.service.signIn(with: .google, presenting: UIViewController())

        #expect(harness.authService.signInKinds == [.google])
        #expect(harness.pushService.callCount == 1)
    }

    // Apple used to skip this entirely, so its subscriptions never displayed.
    @Test func signInRequestsPushAuthorizationForApple() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }

        try await harness.service.signIn(with: .apple, presenting: UIViewController())

        #expect(harness.authService.signInKinds == [.apple])
        #expect(harness.pushService.callCount == 1)
    }

    @Test(arguments: [nil, "fid-1"])
    func signInRegistersForPushAgainOnlyWithoutAFID(fid: String?) async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.pushService.fid = fid

        try await harness.service.signIn(with: .google, presenting: UIViewController())

        let registered = harness.callLog.entries.contains("push.registerForRemoteNotifications")
        #expect(registered == (fid == nil))
    }

    @Test func canceledSignInIsNotAnErrorAndSkipsPush() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.signInError = AuthError.canceled

        try await harness.service.signIn(with: .apple, presenting: UIViewController())

        #expect(harness.pushService.callCount == 0)
    }

    @Test func signInFailureIsWrapped() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.signInError = MockError.boom

        await #expect(throws: MyTBASessionError.self) {
            try await harness.service.signIn(with: .google, presenting: UIViewController())
        }
        #expect(harness.pushService.callCount == 0)
    }

    @Test func pushAuthorizationFailureIsWrappedSeparately() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.pushService.error = MockError.boom

        var caught: MyTBASessionError?
        do {
            try await harness.service.signIn(with: .google, presenting: UIViewController())
        } catch let error as MyTBASessionError {
            caught = error
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }

        guard case .pushAuthorization = caught else {
            Issue.record("Expected .pushAuthorization, got \(String(describing: caught))")
            return
        }
        // Sign in itself still succeeded.
        #expect(harness.authService.isSignedIn)
    }

    // MARK: - Sign out

    @Test func signOutUnregistersThenSignsOutThenClearsStores() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)

        try await harness.service.signOut()

        #expect(
            harness.callLog.entries == [
                "push.cancelTBARegistration", "myTBA.unregister", "auth.signOut",
            ]
        )
        #expect(harness.stores.favorites.favorites.isEmpty)
        #expect(harness.stores.subscriptions.subscriptions.isEmpty)
    }

    @Test func signOutToleratesA404FromUnregister() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.myTBA.unregisterError = MyTBAError.error(404, "Not found")

        try await harness.service.signOut()

        #expect(harness.authService.signOutCallCount == 1)
        #expect(harness.stores.favorites.favorites.isEmpty)
        #expect(harness.reporter.errors.isEmpty)
    }

    @Test func signOutRefusesWhenTBACantBeTold() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.myTBA.unregisterError = MyTBAError.error(500, "Server error")

        let error = await #expect(throws: MyTBASessionError.self) {
            try await harness.service.signOut()
        }
        #expect(Self.unregisterCause(error) == .error(500, "Server error"))
        #expect(
            harness.callLog.entries == [
                "push.cancelTBARegistration", "myTBA.unregister", "push.registerWithTBA",
            ]
        )
        #expect(harness.reporter.errors.count == 1)
        #expect(harness.authService.signOutCallCount == 0)
        #expect(harness.stores.favorites.favorites.count == 1)
        #expect(harness.stores.subscriptions.subscriptions.count == 1)
    }

    private static func unregisterCause(_ error: MyTBASessionError?) -> MyTBAError? {
        guard case .unregister(let cause)? = error else { return nil }
        return cause as? MyTBAError
    }

    @Test func signOutLeavesStoresIntactWhenAuthSignOutFails() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.authService.signOutError = MockError.boom

        await #expect(throws: MockError.boom) {
            try await harness.service.signOut()
        }
        #expect(harness.callLog.entries.last == "push.registerWithTBA")
        #expect(harness.stores.favorites.favorites.count == 1)
        #expect(harness.stores.subscriptions.subscriptions.count == 1)
    }

    // MARK: - Delete account

    @Test func deleteAccountRevokesThenDeletesThenSignsOut() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)

        try await harness.service.deleteAccount(presenting: UIViewController())

        #expect(
            harness.callLog.entries == [
                "auth.revokeProviderAccess", "push.cancelTBARegistration", "myTBA.deleteAccount",
                "auth.signOut",
            ]
        )
        #expect(harness.stores.favorites.favorites.isEmpty)
        #expect(harness.stores.subscriptions.subscriptions.isEmpty)
    }

    @Test func cancelingTheAppleSheetDeletesNothing() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.authService.revokeError = AuthError.canceled

        await #expect(throws: AuthError.canceled) {
            try await harness.service.deleteAccount(presenting: UIViewController())
        }
        #expect(harness.callLog.entries == ["auth.revokeProviderAccess"])
        #expect(harness.stores.favorites.favorites.count == 1)
    }

    @Test func deleteAccountStaysSignedInWhenTheServerRefuses() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.myTBA.deleteAccountError = MyTBAError.error(403, "App Check verification failed")

        await #expect(throws: MyTBAError.error(403, "App Check verification failed")) {
            try await harness.service.deleteAccount(presenting: UIViewController())
        }
        #expect(harness.callLog.entries.last == "push.registerWithTBA")
        #expect(harness.authService.signOutCallCount == 0)
        #expect(harness.reporter.errors.count == 1)
        #expect(harness.stores.favorites.favorites.count == 1)
        #expect(harness.stores.subscriptions.subscriptions.count == 1)
    }

    @Test func deleteAccountSucceedsWhenOnlyTheLocalSignOutFails() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.authService.signOutError = MockError.boom

        try await harness.service.deleteAccount(presenting: UIViewController())

        #expect(harness.reporter.errors.count == 1)
        #expect(harness.stores.favorites.favorites.isEmpty)
    }

    // MARK: - Refresh

    private static func waitForFavorites(_ harness: Harness, keys: [String]) async -> [String] {
        for _ in 0..<200 where harness.stores.favorites.favorites.map(\.modelKey) != keys {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return harness.stores.favorites.favorites.map(\.modelKey)
    }

    @Test func refreshReplacesTheStoresWithTheServersLists() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)
        harness.authService.isSignedIn = true
        harness.myTBA.favorites = [MyTBAFavorite(modelKey: "2026casj", modelType: .event)]

        try await harness.service.refresh()

        #expect(harness.stores.favorites.favorites.map(\.modelKey) == ["2026casj"])
        #expect(harness.stores.subscriptions.subscriptions.isEmpty)
    }

    @Test func refreshDropsNotificationTypesTBANeverSends() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.isSignedIn = true
        let team = MyTBAModelID(modelType: .team, modelKey: "frc2337")
        let event = MyTBAModelID(modelType: .event, modelKey: "2026casj")
        harness.myTBA.subscriptions = [
            MyTBASubscription(
                modelKey: team.modelKey,
                modelType: .team,
                notifications: [.upcomingMatch, .mediaPosted, .scheduleUpdated, .matchVideo]
            ),
            MyTBASubscription(
                modelKey: event.modelKey,
                modelType: .event,
                notifications: [.scheduleUpdated, .finalResults, .matchVideo]
            ),
        ]

        try await harness.service.refresh()

        let store = harness.stores.subscriptions
        #expect(store.subscription(for: team)?.notifications == [.upcomingMatch, .matchVideo])
        #expect(store.subscription(for: event)?.notifications == [.scheduleUpdated, .matchVideo])
    }

    @Test(
        arguments: [(.team, .mediaPosted), (.team, .scheduleUpdated), (.event, .finalResults)]
            as [(MyTBAModelType, NotificationType)]
    )
    func refreshDropsSubscriptionsTBANeverSends(
        modelType: MyTBAModelType,
        notificationType: NotificationType
    ) async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.isSignedIn = true
        harness.myTBA.subscriptions = [
            MyTBASubscription(
                modelKey: "key",
                modelType: modelType,
                notifications: [notificationType]
            )
        ]

        try await harness.service.refresh()

        #expect(harness.stores.subscriptions.subscriptions.isEmpty)
    }

    @Test func refreshLeavesTheStoresAloneWhenSignedOut() async throws {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        Self.seedStores(harness)

        try await harness.service.refresh()

        #expect(harness.stores.favorites.favorites.count == 1)
        #expect(harness.stores.subscriptions.subscriptions.count == 1)
    }

    @Test func comingBackToTheForegroundRefreshes() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.isSignedIn = true
        harness.myTBA.favorites = [MyTBAFavorite(modelKey: "frc254", modelType: .team)]
        harness.service.start()

        NotificationCenter.default.post(
            name: UIApplication.willEnterForegroundNotification,
            object: UIApplication.shared
        )

        #expect(await Self.waitForFavorites(harness, keys: ["frc254"]) == ["frc254"])
    }

    private static func enterForeground() {
        NotificationCenter.default.post(
            name: UIApplication.willEnterForegroundNotification,
            object: UIApplication.shared
        )
    }

    @Test func comingToTheForegroundSignedInAsksForNotifications() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.isSignedIn = true
        harness.service.start()

        Self.enterForeground()

        for _ in 0..<200 where harness.pushService.callCount == 0 {
            try? await Task.sleep(for: .milliseconds(10))
        }
        // Tests run in parallel, and others post this notification too.
        #expect(harness.pushService.callCount >= 1)
    }

    @Test func comingToTheForegroundSignedOutDoesNotAsk() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.service.start()

        Self.enterForeground()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(harness.pushService.callCount == 0)
    }

    @Test func missingNotificationsNeedsASignInASubscriptionAndNoPermission() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.pushService.authorizationStatus = .denied
        harness.authService.isSignedIn = true
        await harness.service.updateNotificationStatus()
        #expect(!harness.service.isMissingNotifications)

        Self.seedStores(harness)
        #expect(harness.service.isMissingNotifications)

        harness.authService.isSignedIn = false
        #expect(!harness.service.isMissingNotifications)

        harness.authService.isSignedIn = true
        harness.pushService.authorizationStatus = .authorized
        await harness.service.updateNotificationStatus()
        #expect(!harness.service.isMissingNotifications)
    }

    @Test func restoringASessionRefreshes() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.restoreResult = true
        harness.authService.isSignedIn = true
        harness.myTBA.favorites = [MyTBAFavorite(modelKey: "frc1114", modelType: .team)]

        await harness.service.restorePreviousSignIn()

        #expect(await Self.waitForFavorites(harness, keys: ["frc1114"]) == ["frc1114"])
    }

    // MARK: - Restore

    @Test func restoreRequestsPushOnlyWhenASessionCameBack() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.restoreResult = false

        await harness.service.restorePreviousSignIn()

        #expect(harness.pushService.callCount == 0)
    }

    @Test func restoreRequestsPushWhenASessionWasRestored() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.restoreResult = true

        await harness.service.restorePreviousSignIn()

        #expect(harness.pushService.callCount == 1)
    }

    // A silent push can launch the app straight into the background, where the
    // permission alert has no one to answer it.
    @Test func restoreSkipsPushPromptWhenLaunchedIntoTheBackground() async {
        let harness = Self.makeHarness(applicationState: .background)
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.restoreResult = true

        await harness.service.restorePreviousSignIn()

        #expect(harness.authService.restoreCallCount == 1)
        #expect(harness.pushService.callCount == 0)
    }

    @Test func restoreRequestsPushPromptWhenLaunchedIntoTheForeground() async {
        let harness = Self.makeHarness(applicationState: .active)
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.restoreResult = true

        await harness.service.restorePreviousSignIn()

        #expect(harness.pushService.callCount == 1)
    }

    @Test func restoreReportsPushFailureWithoutThrowing() async {
        let harness = Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.directory) }
        harness.authService.restoreResult = true
        harness.pushService.error = MockError.boom

        await harness.service.restorePreviousSignIn()

        #expect(harness.reporter.errors.count == 1)
    }
}
