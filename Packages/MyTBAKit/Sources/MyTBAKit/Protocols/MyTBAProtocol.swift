import Foundation

@MainActor
public protocol MyTBAProtocol: AnyObject {
    func ping() async throws -> MyTBABaseResponse
    func register() async throws -> MyTBABaseResponse
    func unregister() async throws -> MyTBABaseResponse
    func fetchFavorites() async throws -> [MyTBAFavorite]
    func fetchSubscriptions() async throws -> [MyTBASubscription]
    func updatePreferences(
        modelKey: String,
        modelType: MyTBAModelType,
        favorite: Bool,
        notifications: [NotificationType]
    ) async throws -> MyTBAPreferencesMessageResponse
    func deleteAccount() async throws -> MyTBABaseResponse
}

extension MyTBA: MyTBAProtocol {}
