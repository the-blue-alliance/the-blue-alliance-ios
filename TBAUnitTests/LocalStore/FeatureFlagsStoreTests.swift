import Foundation
import Testing

@testable import The_Blue_Alliance

struct FeatureFlagsStoreTests {

    private static let flag = FeatureFlag(
        name: "feature",
        title: "Feature",
        requiresRelaunch: false
    )

    @Test func flagsDefaultOff() {
        let store = FeatureFlagsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        #expect(store.isEnabled(Self.flag) == false)
    }

    @Test func flagRoundTripsThroughDefaultsUnderItsKey() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = FeatureFlagsStore(defaults: defaults)

        store.setEnabled(true, for: Self.flag)
        #expect(store.isEnabled(Self.flag) == true)
        #expect(FeatureFlagsStore(defaults: defaults).isEnabled(Self.flag) == true)
        #expect(defaults.bool(forKey: "kTBAFeatureFlag.feature") == true)

        store.setEnabled(false, for: Self.flag)
        #expect(FeatureFlagsStore(defaults: defaults).isEnabled(Self.flag) == false)
    }

    @Test func pruneDropsRetiredFlagsAndLeavesEverythingElse() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = FeatureFlagsStore(defaults: defaults)
        store.setEnabled(true, for: Self.flag)
        defaults.set(true, forKey: "kTBAFeatureFlag.dashboard")
        defaults.set("bypass", forKey: "kTBACachePolicy")

        store.pruneRetiredFlags(keeping: [Self.flag])

        #expect(store.isEnabled(Self.flag) == true)
        #expect(defaults.object(forKey: "kTBAFeatureFlag.dashboard") == nil)
        #expect(defaults.string(forKey: "kTBACachePolicy") == "bypass")
    }

}
