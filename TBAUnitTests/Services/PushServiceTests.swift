import Foundation
import MyTBAKit
import Testing

@testable import The_Blue_Alliance

final class MockRemoteNotificationRegistrar: RemoteNotificationRegistering {
    func registerForRemoteNotifications(completion: (((any Error)?) -> Void)?) {}
}

@MainActor
struct PushServiceTests {

    let authService = MockAuthService()
    let myTBA = MockSessionMyTBA()
    let reporter = MockReporter()

    func makePushService(
        registerWithFirebase: @escaping () async throws -> Void = {}
    ) -> PushService {
        PushService(
            reporter: reporter,
            authService: authService,
            myTBA: myTBA,
            registrar: MockRemoteNotificationRegistrar(),
            registerWithFirebase: registerWithFirebase
        )
    }

    func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func theAPNSTokenRegistersWithFirebase() async {
        var registerCallCount = 0
        let pushService = makePushService { registerCallCount += 1 }

        pushService.didReceiveAPNSToken()
        await waitUntil { registerCallCount == 1 }

        #expect(registerCallCount == 1)
    }

    @Test func aFailedFirebaseRegistrationIsReported() async {
        let pushService = makePushService { throw MockError.boom }

        pushService.didReceiveAPNSToken()
        await waitUntil { reporter.errors.count == 1 }

        #expect(reporter.errors.count == 1)
        #expect(pushService.fid == nil)
    }

    @Test func firebaseRegisteringTheFIDRegistersWithTBA() async {
        authService.isSignedIn = true
        let pushService = makePushService()
        // Lets the sign-in trigger go first, so the FID is what registers.
        try? await Task.sleep(for: .milliseconds(50))
        #expect(myTBA.registerCallCount == 0)

        pushService.didReceiveRegistration("fid-1")
        await waitUntil { myTBA.registerCallCount > 0 }

        #expect(pushService.fid == "fid-1")
        #expect(myTBA.registerCallCount > 0)
    }

    @Test func signingInRegistersWithTBA() async {
        let pushService = makePushService()
        pushService.didReceiveRegistration("fid-1")
        #expect(myTBA.registerCallCount == 0)

        authService.isSignedIn = true
        await waitUntil { myTBA.registerCallCount == 1 }

        #expect(myTBA.registerCallCount == 1)
    }

    @Test func tbaRegistrationWaitsForFirebaseToRegisterTheFID() async {
        authService.isSignedIn = true
        let pushService = makePushService()

        pushService.registerWithTBA()
        pushService.didReceiveRegistration(nil)
        await pushService.cancelTBARegistration()

        #expect(pushService.fid == nil)
        #expect(myTBA.registerCallCount == 0)
    }

    @Test func cancelingWaitsForTheTBARegistrationToEnd() async {
        myTBA.holdsRegister = true
        let pushService = makePushService()
        pushService.didReceiveRegistration("fid-1")
        authService.isSignedIn = true
        await waitUntil { myTBA.isRegistering }
        #expect(myTBA.isRegistering)

        await pushService.cancelTBARegistration()

        #expect(!myTBA.isRegistering)
        #expect(reporter.errors.isEmpty)
    }

}
