import Foundation
import MyTBAKit
import Observation
import TBAAPI
import TBAAuth
import UIKit
import UserNotifications

@testable import The_Blue_Alliance

struct Unstubbed: Error {}

extension UIWindow {

    /// A phone-sized window attached to the test host's scene.
    static func makeForTesting() -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.first as! UIWindowScene
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        return window
    }

}

/// Every endpoint throws until a test stubs it; add a stored property per endpoint as needed.
@MainActor
final class MockTBAAPI: TBAAPIProtocol {

    var teams: [TeamSimple] = []
    var teamsByKey: [TeamKey: Team] = [:]
    var eventsByKey: [EventKey: Event] = [:]
    var matchesByKey: [String: Match] = [:]
    var teamEventsByYear: [Int: [Event]] = [:]
    var districtsByTeamKey: [TeamKey: [District]] = [:]
    var rankingsByDistrictKey: [String: [DistrictRanking]] = [:]
    var districtsByYear: [Int: [District]] = [:]
    var regionalRankingsByYear: [Int: [RegionalRanking]] = [:]
    var regionalAdvancementByYear: [Int: [TeamKey: RegionalAdvancement]] = [:]
    /// Latency applied to every stubbed endpoint, so tests can interleave work
    /// with in-flight requests the way the network does.
    var latency: Duration = .zero
    /// Lets a cancelled request still return its result, the way a response
    /// that has already left the network does.
    var latencyIgnoresCancellation = false
    private(set) var statusRequestCount = 0

    private func stub<T>(_ value: T?) async throws -> T {
        if latency > .zero, latencyIgnoresCancellation {
            let latency = latency
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + latency.timeInterval) {
                    continuation.resume()
                }
            }
        } else if latency > .zero {
            try await Task.sleep(for: latency)
        }
        guard let value else { throw Unstubbed() }
        return value
    }

    func setCachePolicy(_ policy: TBAAPI.CachePolicy) async {}
    func clearCache() async {}
    func getStatus() async throws -> APIStatus {
        statusRequestCount += 1
        return try await stub(nil)
    }
    func getSearchIndex() async throws -> SearchIndex { throw Unstubbed() }
    func allTeams() async throws -> [Team] { throw Unstubbed() }
    func allTeamsSimple() async throws -> [TeamSimple] { teams }
    func team(key teamKey: TeamKey) async throws -> Team {
        try await stub(teamsByKey[teamKey])
    }
    func teamYearsParticipated(key teamKey: TeamKey) async throws -> [Int] { throw Unstubbed() }
    func teamDistricts(key teamKey: TeamKey) async throws -> [District] {
        try await stub(districtsByTeamKey[teamKey])
    }
    func teamEventsByYear(key teamKey: TeamKey, year: Int) async throws -> [Event] {
        try await stub(teamEventsByYear[year])
    }
    func teamEventMatches(teamKey: TeamKey, eventKey: EventKey) async throws -> [Match] {
        throw Unstubbed()
    }
    func teamEventAwards(teamKey: TeamKey, eventKey: EventKey) async throws -> [Award] {
        throw Unstubbed()
    }
    func teamEventStatus(teamKey: TeamKey, eventKey: EventKey) async throws -> TeamEventStatus {
        throw Unstubbed()
    }
    func teamEventsStatusesByYear(teamKey: TeamKey, year: Int) async throws -> [EventKey:
        TeamEventStatus?]
    { throw Unstubbed() }
    func teamMediaByYear(teamKey: TeamKey, year: Int) async throws -> [Media] { throw Unstubbed() }
    func eventTeamsStatuses(key eventKey: EventKey) async throws -> [String: TeamEventStatus] {
        throw Unstubbed()
    }
    func eventsByYear(_ year: Int) async throws -> [Event] { throw Unstubbed() }
    func event(key eventKey: EventKey) async throws -> Event {
        try await stub(eventsByKey[eventKey])
    }
    func eventTeams(key eventKey: EventKey) async throws -> [Team] { throw Unstubbed() }
    func eventTeamsSimple(key eventKey: EventKey) async throws -> [TeamSimple] { throw Unstubbed() }
    func eventRankings(key eventKey: EventKey) async throws -> EventRanking { throw Unstubbed() }
    func eventAlliances(key eventKey: EventKey) async throws -> [EliminationAlliance]? {
        throw Unstubbed()
    }
    func eventAwards(key eventKey: EventKey) async throws -> [Award] { throw Unstubbed() }
    func eventDistrictPoints(key eventKey: EventKey) async throws -> EventDistrictPoints {
        throw Unstubbed()
    }
    func regionalChampsPoolPoints(key eventKey: EventKey) async throws -> EventDistrictPoints {
        throw Unstubbed()
    }
    func eventInsights(key eventKey: EventKey) async throws -> EventInsights { throw Unstubbed() }
    func eventMatches(key eventKey: EventKey) async throws -> [Match] { throw Unstubbed() }
    func match(key matchKey: String) async throws -> Match {
        try await stub(matchesByKey[matchKey])
    }
    func eventOPRs(key eventKey: EventKey) async throws -> EventOPRs { throw Unstubbed() }
    func districtsByYear(_ year: Int) async throws -> [District] {
        try await stub(districtsByYear[year])
    }
    func districtEvents(key districtKey: String) async throws -> [Event] { throw Unstubbed() }
    func districtTeams(key districtKey: String) async throws -> [Team] { throw Unstubbed() }
    func districtTeamsSimple(key districtKey: String) async throws -> [TeamSimple] {
        throw Unstubbed()
    }
    func districtRankings(key districtKey: String) async throws -> [DistrictRanking]? {
        try await stub(rankingsByDistrictKey[districtKey])
    }
    func regionalAdvancement(year: Int) async throws -> [TeamKey: RegionalAdvancement]? {
        try await stub(regionalAdvancementByYear[year])
    }
    func regionalRankings(year: Int) async throws -> [RegionalRanking]? {
        try await stub(regionalRankingsByYear[year])
    }

}

@Observable
final class MockStatusService: StatusServiceProtocol {
    var status: AppStatus = .default
    var currentSeason: Int { status.currentSeason }
    var maxSeason: Int { status.maxSeason }
    func start() {}
}

final class MockURLOpener: URLOpener {
    private(set) var opened: [URL] = []
    func canOpenURL(_ url: URL) -> Bool { true }
    func open(_ url: URL) {
        opened.append(url)
    }
}

extension Dependencies {

    static func mock(
        api: MockTBAAPI = MockTBAAPI(),
        authorizationStatus: UNAuthorizationStatus = .authorized
    ) -> Dependencies {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let callLog = CallLog()
        let authService = MockAuthService(callLog: callLog)
        let myTBA = MockSessionMyTBA(callLog: callLog)
        let pushService = MockPushService(callLog: callLog)
        pushService.authorizationStatus = authorizationStatus
        let reporter = MockReporter()
        let stores = MyTBAStores(
            favorites: FavoritesStore(fileURL: directory.appendingPathComponent("favorites.json")),
            subscriptions: SubscriptionsStore(
                fileURL: directory.appendingPathComponent("subscriptions.json")
            )
        )
        return Dependencies(
            api: api,
            appSettings: AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!),
            authService: authService,
            myTBA: myTBA,
            myTBAStores: stores,
            myTBASession: MyTBASessionService(
                authService: authService,
                myTBA: myTBA,
                myTBAStores: stores,
                pushService: pushService,
                reporter: reporter,
                applicationState: { .active }
            ),
            reporter: reporter,
            statusService: MockStatusService(),
            urlOpener: MockURLOpener()
        )
    }

}

extension Duration {
    fileprivate var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
