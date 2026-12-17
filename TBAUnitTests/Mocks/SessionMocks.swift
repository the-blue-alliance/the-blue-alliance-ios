import Foundation
import MyTBAKit
import Observation
import TBAAuth
import TBAUtils
import UIKit
import UserNotifications

@testable import The_Blue_Alliance

/// Ordered record of calls across mocks, so tests can assert sequencing.
final class CallLog {
    private(set) var entries: [String] = []

    func append(_ entry: String) {
        entries.append(entry)
    }
}

enum MockError: Error, Equatable {
    case boom
}

@MainActor
@Observable
final class MockAuthService: AuthServiceProtocol {

    let callLog: CallLog

    var isSignedIn: Bool = false
    var currentProviderKind: AuthProviderKind?
    var signInError: (any Error)?
    var signOutError: (any Error)?
    var revokeError: (any Error)?
    var restoreResult: Bool = false

    private(set) var signInKinds: [AuthProviderKind] = []
    private(set) var signOutCallCount = 0
    private(set) var restoreCallCount = 0

    init(callLog: CallLog = CallLog()) {
        self.callLog = callLog
    }

    func start() {}
    func handle(_ url: URL) -> Bool { false }

    func signIn(
        with kind: AuthProviderKind,
        presenting viewController: UIViewController
    ) async throws {
        callLog.append("auth.signIn")
        signInKinds.append(kind)
        if let signInError {
            throw signInError
        }
        isSignedIn = true
    }

    func signOut() throws {
        callLog.append("auth.signOut")
        signOutCallCount += 1
        if let signOutError {
            throw signOutError
        }
        isSignedIn = false
    }

    func revokeProviderAccess(presenting viewController: UIViewController) async throws {
        callLog.append("auth.revokeProviderAccess")
        if let revokeError {
            throw revokeError
        }
    }

    func restorePreviousSignIn() async -> Bool {
        callLog.append("auth.restore")
        restoreCallCount += 1
        return restoreResult
    }
}

final class MockPushService: PushServiceProtocol {

    let callLog: CallLog
    var error: (any Error)?
    var fid: String?
    var authorizationStatus: UNAuthorizationStatus = .authorized
    private(set) var callCount = 0

    init(callLog: CallLog = CallLog()) {
        self.callLog = callLog
    }

    func registerForRemoteNotifications(_ completion: (((any Error)?) -> Void)?) {
        callLog.append("push.registerForRemoteNotifications")
    }

    func notificationAuthorizationStatus() async -> UNAuthorizationStatus {
        authorizationStatus
    }

    @discardableResult
    func requestAuthorizationForNotifications() async throws -> Bool {
        callLog.append("push.requestAuthorization")
        callCount += 1
        if let error {
            throw error
        }
        return true
    }

    func registerWithTBA() {
        callLog.append("push.registerWithTBA")
    }

    func cancelTBARegistration() async {
        callLog.append("push.cancelTBARegistration")
    }
}

final class MockSessionMyTBA: MyTBAProtocol {

    let callLog: CallLog
    var unregisterError: (any Error)?
    var deleteAccountError: (any Error)?
    var holdsRegister = false
    private(set) var unregisterCallCount = 0
    private(set) var registerCallCount = 0
    private(set) var isRegistering = false

    init(callLog: CallLog = CallLog()) {
        self.callLog = callLog
    }

    /// `MyTBABaseResponse`'s memberwise init is internal to MyTBAKit, so build
    /// one the way the real client does - by decoding.
    private static func baseResponse() throws -> MyTBABaseResponse {
        let json = Data(#"{"code": 200, "message": ""}"#.utf8)
        return try JSONDecoder().decode(MyTBABaseResponse.self, from: json)
    }

    func unregister() async throws -> MyTBABaseResponse {
        callLog.append("myTBA.unregister")
        unregisterCallCount += 1
        if let unregisterError {
            throw unregisterError
        }
        return try Self.baseResponse()
    }

    func deleteAccount() async throws -> MyTBABaseResponse {
        callLog.append("myTBA.deleteAccount")
        if let deleteAccountError {
            throw deleteAccountError
        }
        return try Self.baseResponse()
    }

    func ping() async throws -> MyTBABaseResponse {
        return try Self.baseResponse()
    }

    func register() async throws -> MyTBABaseResponse {
        registerCallCount += 1
        isRegistering = true
        defer { isRegistering = false }
        while holdsRegister {
            try await Task.sleep(for: .milliseconds(10))
        }
        return try Self.baseResponse()
    }

    var favorites: [MyTBAFavorite] = []
    var subscriptions: [MyTBASubscription] = []

    func fetchFavorites() async throws -> [MyTBAFavorite] { favorites }
    func fetchSubscriptions() async throws -> [MyTBASubscription] { subscriptions }

    func updatePreferences(
        modelKey: String,
        modelType: MyTBAModelType,
        favorite: Bool,
        notifications: [NotificationType]
    ) async throws -> MyTBAPreferencesMessageResponse {
        throw MockError.boom
    }
}

final class MockReporter: Reporter {
    private(set) var errors: [any Error] = []
    private(set) var messages: [String] = []

    func record(_ error: any Error) {
        errors.append(error)
    }

    func log(_ message: String) {
        messages.append(message)
    }
}
