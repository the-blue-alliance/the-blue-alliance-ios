import Testing

@testable import TBAAPI

struct RegionalAdvancementHelpersTests {

    private func advancement(
        _ status: RegionalAdvancement.CmpStatusPayload,
        awardName: String? = nil,
        poolWeek: Int? = nil
    ) -> RegionalAdvancement {
        RegionalAdvancement(
            cmp: status != .notInvited,
            cmpStatus: status,
            qualifyingAwardName: awardName,
            qualifyingPoolWeek: poolWeek
        )
    }

    @Test func statusText_preQualified() {
        #expect(advancement(.preQualified).statusText == "Pre-Qualified")
    }

    @Test func statusText_eventQualified_usesAwardName() {
        #expect(
            advancement(.eventQualified, awardName: "Impact Award").statusText == "Impact Award"
        )
        #expect(advancement(.eventQualified).statusText == "Event Qualified")
    }

    @Test func statusText_poolQualified_usesWeek() {
        #expect(advancement(.poolQualified, poolWeek: 3).statusText == "Week 3 Pool")
        #expect(advancement(.poolQualified).statusText == "Pool Qualified")
    }

    @Test func statusText_declined() {
        #expect(advancement(.declined).statusText == "Declined")
    }

    @Test func statusText_notInvited_isNil() {
        #expect(advancement(.notInvited).statusText == nil)
    }
}
