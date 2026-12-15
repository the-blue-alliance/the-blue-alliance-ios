import Foundation
import Testing

@testable import MyTBAKit

@MainActor
struct MyTBAPreferencesTests {

    let myTBA = MockMyTBA()

    @Test func preferences() async throws {
        try myTBA.stub(for: "model/setPreferences")
        let response = try await myTBA.updatePreferences(
            modelKey: "2018ckw0",
            modelType: .event,
            favorite: true,
            notifications: []
        )
        #expect(response.favorite.code == 200)
        #expect(response.subscription.code == 200)
    }

    // TBA compares it with the `device_uuid` from /register.
    @Test func preferencesSendsDeviceUUID() async throws {
        try myTBA.stub(for: "model/setPreferences")
        _ = try await myTBA.updatePreferences(
            modelKey: "2018ckw0",
            modelType: .event,
            favorite: true,
            notifications: []
        )

        let request = try #require(myTBA.session.lastRequest)
        let body = try #require(request.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["device_key"] as? String == "abcd123")
    }

    @Test func preferencesUnauthorized() async throws {
        try myTBA.stub(for: "model/setPreferences", code: 401)
        let error = await #expect(throws: MyTBAError.self) {
            try await myTBA.updatePreferences(
                modelKey: "2018ckw0",
                modelType: .event,
                favorite: true,
                notifications: []
            )
        }
        #expect(error?.code == 401)
    }

}
