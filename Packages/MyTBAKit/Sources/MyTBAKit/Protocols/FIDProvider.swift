public protocol FIDProvider: AnyObject, Sendable {
    func fid() async throws -> String
}
