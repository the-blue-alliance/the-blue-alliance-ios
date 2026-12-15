public protocol FIDProvider: AnyObject, Sendable {
    /// This install's Firebase Installation ID, which FCM delivers its notifications to.
    func fid() async throws -> String
}
