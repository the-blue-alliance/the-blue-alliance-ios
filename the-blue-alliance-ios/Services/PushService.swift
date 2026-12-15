import FirebaseMessaging
import Foundation
import MyTBAKit
import Observation
import TBAAuth
import TBAUtils
import UserNotifications
import UIKit

protocol RemoteNotificationRegistering: AnyObject {
    func registerForRemoteNotifications(completion: (((any Error)?) -> Void)?)
}

protocol PushServiceProtocol: AnyObject {
    /// This install's Firebase Installation ID, once FCM has confirmed it delivers to it.
    /// TBA can't have it before then: registering it deletes the install's old FCM token,
    /// which may be the only way pushes still reach it.
    var fid: String? { get }
    func registerForRemoteNotifications(_ completion: (((any Error)?) -> Void)?)
    @discardableResult func requestAuthorizationForNotifications() async throws -> Bool
    /// Registers this device with TBA, retrying until it succeeds. Does nothing when signed
    /// out or without a `fid`.
    func registerWithTBA()
    /// Stops `registerWithTBA()` and waits for it to end, so it can't re-add the device
    /// after sign-out removes it.
    func cancelTBARegistration() async
}

// PushService registers this install's FID with Firebase and TBA, and handles APNS messages.
// Has to be an NSObject subclass so we can be a UNUserNotificationCenterDelegate
class PushService: NSObject, PushServiceProtocol {

    private let reporter: any Reporter
    private let authService: any AuthServiceProtocol
    private let myTBA: any MyTBAProtocol
    private let registrar: any RemoteNotificationRegistering
    private let registerWithFirebase: () async throws -> Void
    weak var router: (any PushNotificationRouting)?

    private(set) var fid: String?

    private var registerTask: Task<Void, Never>?
    private var signInObservation: Task<Void, Never>?

    init(
        reporter: any Reporter,
        authService: any AuthServiceProtocol,
        myTBA: any MyTBAProtocol,
        registrar: any RemoteNotificationRegistering,
        registerWithFirebase: @escaping () async throws -> Void = {
            try await Messaging.messaging().register()
        }
    ) {
        self.reporter = reporter
        self.authService = authService
        self.myTBA = myTBA
        self.registrar = registrar
        self.registerWithFirebase = registerWithFirebase

        super.init()

        observeSignIn()
    }

    isolated deinit {
        signInObservation?.cancel()
    }

    func registerForRemoteNotifications(_ completion: (((any Error)?) -> Void)?) {
        registrar.registerForRemoteNotifications(completion: completion)
    }

    /// Firebase needs the APNs token to register the FID, and has to be asked: an upgraded
    /// install has an FCM token cached, so Firebase doesn't register the FID on its own.
    func didReceiveAPNSToken() {
        Task {
            do {
                try await registerWithFirebase()
            } catch {
                reporter.record(error)
            }
        }
    }

}

extension PushService {

    @discardableResult
    func requestAuthorizationForNotifications() async throws -> Bool {
        return try await UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .badge, .sound]
        )
    }

    // Both triggers (auth state, Firebase's registration) land here and either can come first.
    func registerWithTBA() {
        registerTask?.cancel()
        guard authService.isSignedIn, fid != nil else {
            return
        }
        registerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    _ = try await myTBA.register()
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    reporter.record(error)
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func cancelTBARegistration() async {
        registerTask?.cancel()
        await registerTask?.value
    }

}

extension PushService {

    // Firebase re-reports the current state when it starts listening, so only a real change acts.
    private func observeSignIn() {
        let authService = authService
        signInObservation = Task { [weak self] in
            var wasSignedIn: Bool?
            for await isSignedIn in Observations({ authService.isSignedIn }) {
                guard let self else { return }
                guard isSignedIn != wasSignedIn else { continue }
                wasSignedIn = isSignedIn
                if isSignedIn {
                    registerWithTBA()
                } else {
                    registerTask?.cancel()
                }
            }
        }
    }

}

extension PushService: MessagingDelegate {

    // Firebase delivers this on the main thread (-[FIRMessaging notifyDelegateOfFCMTokenAvailability]),
    // at every launch once the FID is registered, and after each `register()`.
    func messaging(_ messaging: Messaging, didReceiveRegistration installationId: String?) {
        didReceiveRegistration(installationId)
    }

    // Separate from the delegate method so tests don't need a `Messaging` instance.
    func didReceiveRegistration(_ fid: String?) {
        // nil if `register()` beats Firebase loading a FID it registered before. Firebase
        // calls back again once it has.
        guard let fid else { return }
        self.fid = fid
        registerWithTBA()
    }

}

extension PushService: UNUserNotificationCenterDelegate {

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let payload = PushNotificationPayload.parse(notification.request.content.userInfo)
        if case .silentRefresh = payload {
            completionHandler([])
            return
        }
        completionHandler([.banner, .list, .badge, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        guard let payload = PushNotificationPayload.parse(userInfo) else {
            completionHandler()
            return
        }
        router?.handleTap(payload)
        completionHandler()
    }

}
