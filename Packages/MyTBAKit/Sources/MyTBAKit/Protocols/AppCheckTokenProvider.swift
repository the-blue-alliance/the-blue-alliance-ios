public protocol AppCheckTokenProvider: AnyObject, Sendable {
    func appCheckToken() async throws -> String
}
