import TBAAPI
import Testing
import UIKit

@testable import The_Blue_Alliance

@MainActor
struct MatchViewControllerTests {

    private static let matchKey = "2026miket_qm1"

    private static let match = Match(
        key: matchKey,
        compLevel: .qm,
        setNumber: 1,
        matchNumber: 1,
        alliances: Match.AlliancesPayload(
            red: MatchAlliance(
                score: 10,
                teamKeys: ["frc1", "frc2", "frc3"],
                surrogateTeamKeys: [],
                dqTeamKeys: []
            ),
            blue: MatchAlliance(
                score: 20,
                teamKeys: ["frc4", "frc5", "frc6"],
                surrogateTeamKeys: [],
                dqTeamKeys: []
            )
        ),
        winningAlliance: .blue,
        eventKey: "2026miket",
        time: nil,
        actualTime: nil,
        predictedTime: nil,
        videos: []
    )

    private let api = MockTBAAPI()
    private let controller: MatchViewController

    private var info: MatchInfoViewController { controller.infoViewController }

    private var showsNoDataView: Bool { info.backgroundView is NoDataView }

    init() {
        controller = MatchViewController(
            matchKey: Self.matchKey,
            dependencies: .mock(api: api)
        )
        info.loadViewIfNeeded()
    }

    private func refresh() async {
        info.refresh()
        await info.currentRefreshTask?.value
    }

    @Test func theTitleIsNotARawKey() {
        #expect(controller.navigationTitle == "Match")
    }

    @Test func aPlayoffMatchIsRenamedOnceItsEventLoads() async {
        var match = Self.match
        match.key = "2026miket_sf3m1"
        match.compLevel = .sf
        match.setNumber = 3
        var event = Event(
            key: "2026miket",
            name: "Kettering University",
            eventCode: "miket",
            eventType: ._1,
            startDate: "2026-03-05",
            endDate: "2026-03-07",
            year: 2026,
            eventTypeString: "District",
            week: 0,
            webcasts: [],
            divisionKeys: [],
            parentEventKey: nil
        )
        event.playoffType = .doubleElim8Team
        api.matchesByKey = [match.key: match]
        api.eventsByKey = [event.key: event]

        let controller = MatchViewController(match: match, dependencies: .mock(api: api))
        #expect(controller.navigationTitle == "Semis 3-1")
        #expect(controller.navigationSubtitle == nil)

        controller.loadViewIfNeeded()
        for _ in 0..<200 where controller.navigationSubtitle == nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(controller.navigationTitle == "Match 3")
        #expect(controller.navigationSubtitle == "@ \(event.friendlyNameWithYear)")
    }

    @Test func theScoreStaysHiddenUntilTheMatchLoads() async {
        api.matchesByKey = [Self.matchKey: Self.match]
        #expect(info.contentStackView.isHidden)

        await refresh()

        #expect(!info.contentStackView.isHidden)
        #expect(!showsNoDataView)
    }

    @Test func aFailedLoadShowsAMessageUntilARetryWorks() async {
        await refresh()
        #expect(info.contentStackView.isHidden)
        #expect(showsNoDataView)

        api.matchesByKey = [Self.matchKey: Self.match]
        await refresh()
        #expect(!info.contentStackView.isHidden)
        #expect(!showsNoDataView)
    }

}
