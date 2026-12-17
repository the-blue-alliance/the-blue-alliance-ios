import Foundation
import Testing

@testable import MyTBAKit

@MainActor
struct MyTBAAccountTests {

    let myTBA = MockMyTBA()

    @Test func deleteAccountSendsBothTokens() async throws {
        myTBA.idTokenProvider.isSignedIn = true
        try myTBA.stub(for: "account/delete")
        _ = try await myTBA.deleteAccount()

        let request = try #require(myTBA.session.lastRequest)
        #expect(request.url?.path() == "/clientapi/tbaClient/v9/account/delete")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mock-id-token")
        #expect(request.value(forHTTPHeaderField: "X-Firebase-AppCheck") == "mock-app-check-token")
    }

    @Test func deleteAccountSendsNothingWithoutAnAppCheckToken() async throws {
        myTBA.appCheckTokenProvider.stubbedError = URLError(.notConnectedToInternet)
        try myTBA.stub(for: "account/delete")

        await #expect(throws: URLError.self) {
            try await myTBA.deleteAccount()
        }
        #expect(myTBA.session.lastRequest == nil)
    }

    @Test func deleteAccountRefusedByAppCheck() async throws {
        try myTBA.stub(for: "account/delete", code: 403)
        let error = await #expect(throws: MyTBAError.self) {
            try await myTBA.deleteAccount()
        }
        #expect(error == .error(403, "App Check verification failed"))
    }

    @Test func otherRequestsSkipAppCheck() async throws {
        try myTBA.stub(for: "favorites/list")
        _ = try await myTBA.fetchFavorites()

        let request = try #require(myTBA.session.lastRequest)
        #expect(request.value(forHTTPHeaderField: "X-Firebase-AppCheck") == nil)
    }

}
