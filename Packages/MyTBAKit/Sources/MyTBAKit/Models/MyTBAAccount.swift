import Foundation

extension MyTBA {

    public func deleteAccount() async throws -> MyTBABaseResponse {
        let appCheckToken = try await appCheckToken()
        return try await callApi(
            method: "account/delete",
            headers: ["X-Firebase-AppCheck": appCheckToken]
        )
    }

}
