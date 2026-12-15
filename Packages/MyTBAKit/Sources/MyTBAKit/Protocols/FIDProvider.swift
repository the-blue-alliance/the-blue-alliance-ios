public protocol FIDProvider: AnyObject, Sendable {
    /// Firebase Installation ID
    func fid() async throws -> String
}
