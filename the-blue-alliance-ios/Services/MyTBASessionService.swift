import Foundation
import MyTBAKit
import Observation
import TBAAuth
import TBAUtils
import UIKit
import UserNotifications

enum MyTBASessionError: LocalizedError {
    case signIn(any Error)
    case pushAuthorization(any Error)
    case unregister(any Error)

    var errorDescription: String? {
        switch self {
        case .signIn(let error):
            return error.localizedDescription
        case .pushAuthorization(let error):
            return error.localizedDescription
        case .unregister(let error):
            return "Couldn't turn off this device's notifications: \(error.localizedDescription)"
        }
    }
}

/// A myTBA session is more than the Firebase identity behind it: it's also this
/// device's push registration, notification permission, and cached favorites.
/// This sequences those around sign-in and sign-out, so Google and Apple share
/// one flow and `AuthService` never has to know myTBA exists.
@Observable
final class MyTBASessionService {

    private let authService: any AuthServiceProtocol
    private let myTBA: any MyTBAProtocol
    private let myTBAStores: MyTBAStores
    private let pushService: any PushServiceProtocol
    private let reporter: any Reporter
    private let applicationState: @MainActor () -> UIApplication.State
    @ObservationIgnored private var foregroundObserver: NotificationCenter.ObservationToken?

    private(set) var notificationStatus: UNAuthorizationStatus?

    init(
        authService: any AuthServiceProtocol,
        myTBA: any MyTBAProtocol,
        myTBAStores: MyTBAStores,
        pushService: any PushServiceProtocol,
        reporter: any Reporter,
        applicationState: @escaping @MainActor () -> UIApplication.State = {
            UIApplication.shared.applicationState
        }
    ) {
        self.authService = authService
        self.myTBA = myTBA
        self.myTBAStores = myTBAStores
        self.pushService = pushService
        self.reporter = reporter
        self.applicationState = applicationState
    }

    /// Refreshes favorites and subscriptions each time the app comes back to the foreground, so
    /// a change made on the web or another device shows up without a silent push.
    func start() {
        foregroundObserver = NotificationCenter.default.addForegroundObserver { [weak self] in
            guard let self, authService.isSignedIn else { return }
            // Not awaited, so it doesn't wait on the notification prompt below.
            Task { try? await self.refresh() }
            // Deleting the app clears this permission but not the sign-in, which is in the keychain.
            await requestNotificationAuthorization()
        }
    }

    // MARK: - Notification permission

    var isMissingNotifications: Bool {
        guard authService.isSignedIn, !myTBAStores.subscriptions.subscriptions.isEmpty else {
            return false
        }
        return notificationStatus == .denied || notificationStatus == .notDetermined
    }

    func updateNotificationStatus() async {
        notificationStatus = await pushService.notificationAuthorizationStatus()
    }

    func requestNotificationAuthorization() async {
        do {
            try await pushService.requestAuthorizationForNotifications()
        } catch {
            reporter.record(error)
        }
        await updateNotificationStatus()
    }

    // MARK: - Refresh
    //
    // The only place favorites and subscriptions are fetched and saved. The foreground, sign-in,
    // silent pushes, and the myTBA screens all ask for a refresh here, and stars and lists update
    // from the stores.

    func refresh() async throws {
        // Task handles instead of async let, see #996.
        let favorites = Task { try await refreshFavorites() }
        let subscriptions = Task { try await refreshSubscriptions() }
        try await favorites.value
        try await subscriptions.value
    }

    func refreshFavorites() async throws {
        guard authService.isSignedIn else { return }
        let favorites = try await myTBA.fetchFavorites()
        // A sign-out while this was loading has already cleared the store.
        guard authService.isSignedIn else { return }
        myTBAStores.favorites.replaceAll(with: favorites)
    }

    func refreshSubscriptions() async throws {
        guard authService.isSignedIn else { return }
        let subscriptions = try await myTBA.fetchSubscriptions()
        guard authService.isSignedIn else { return }
        myTBAStores.subscriptions.replaceAll(with: Self.removingUnsentTypes(subscriptions))
    }

    // TBA can return saved types it never sends. They have no switch, so nobody could turn them off.
    private static func removingUnsentTypes(
        _ subscriptions: [MyTBASubscription]
    ) -> [MyTBASubscription] {
        subscriptions.compactMap { subscription in
            let sentTypes = subscription.modelType.notificationTypes
            let notifications = subscription.notifications.filter(sentTypes.contains)
            guard !notifications.isEmpty else { return nil }
            return MyTBASubscription(
                modelKey: subscription.modelKey,
                modelType: subscription.modelType,
                notifications: notifications
            )
        }
    }

    func signIn(
        with kind: AuthProviderKind,
        presenting viewController: UIViewController
    ) async throws {
        do {
            try await authService.signIn(with: kind, presenting: viewController)
        } catch AuthError.canceled {
            return
        } catch {
            throw MyTBASessionError.signIn(error)
        }
        // Firebase doesn't retry a registration that failed at launch.
        if pushService.fid == nil {
            pushService.registerForRemoteNotifications(nil)
        }
        // Not awaited, so it doesn't wait on the notification prompt below.
        Task { try? await refresh() }

        // The auth state change already kicked PushService into registering the
        // device. Without this prompt those pushes never display.
        do {
            try await pushService.requestAuthorizationForNotifications()
        } catch {
            throw MyTBASessionError.pushAuthorization(error)
        }
        await updateNotificationStatus()
    }

    func signOut() async throws {
        // Unregister needs an ID token, so it goes before Firebase sign-out. If it fails, so does
        // signing out: nothing else stops this phone getting the old user's notifications.
        await pushService.cancelTBARegistration()

        do {
            _ = try await myTBA.unregister()
        } catch let error as MyTBAError where error.code == 404 {
            // Already unregistered server-side.
        } catch {
            reporter.record(error)
            pushService.registerWithTBA()
            throw MyTBASessionError.unregister(error)
        }

        do {
            try authService.signOut()
        } catch {
            pushService.registerWithTBA()
            throw error
        }

        // After sign-out succeeds, so a failure can't strand us signed in with
        // the cached data already gone.
        myTBAStores.favorites.clear()
        myTBAStores.subscriptions.clear()
    }

    func deleteAccount(presenting viewController: UIViewController) async throws {
        try await authService.revokeProviderAccess(presenting: viewController)

        await pushService.cancelTBARegistration()
        do {
            _ = try await myTBA.deleteAccount()
        } catch {
            reporter.record(error)
            pushService.registerWithTBA()
            throw error
        }

        myTBAStores.favorites.clear()
        myTBAStores.subscriptions.clear()
        do {
            try authService.signOut()
        } catch {
            // Not thrown, since the account is already gone.
            reporter.record(error)
        }
    }

    func restorePreviousSignIn() async {
        guard await authService.restorePreviousSignIn() else {
            return
        }
        // At launch the first foreground refresh runs before the session is back, so it skips.
        Task { try? await refresh() }
        // A silent push can launch us straight into the background, where
        // there's no one to answer a permission alert and a tight time budget
        // to spend. Registering the device doesn't depend on this - the
        // auth-state change drives that - so only the prompt waits.
        guard applicationState() != .background else {
            return
        }
        await requestNotificationAuthorization()
    }
}
