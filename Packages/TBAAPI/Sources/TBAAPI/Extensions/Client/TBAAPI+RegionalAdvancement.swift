import Foundation

nonisolated extension TBAAPI {

    public func regionalAdvancement(year: Int) async throws -> [TeamKey: RegionalAdvancement]? {
        let response = try await client.getRegionalAdvancement(path: .init(year: year))
        switch response {
        case .ok(let ok):
            return try ok.body.json?.additionalProperties
        case .notModified:
            throw TBAAPIError.notModified
        case .unauthorized:
            throw TBAAPIError.unauthorized
        case .notFound:
            throw TBAAPIError.notFound
        case .undocumented(let statusCode, _):
            throw TBAAPIError.unexpectedStatus(statusCode)
        }
    }

    public func regionalRankings(year: Int) async throws -> [RegionalRanking]? {
        let response = try await client.getRegionalRankings(path: .init(year: year))
        switch response {
        case .ok(let ok):
            return try ok.body.json
        case .notModified:
            throw TBAAPIError.notModified
        case .unauthorized:
            throw TBAAPIError.unauthorized
        case .notFound:
            throw TBAAPIError.notFound
        case .undocumented(let statusCode, _):
            throw TBAAPIError.unexpectedStatus(statusCode)
        }
    }
}
