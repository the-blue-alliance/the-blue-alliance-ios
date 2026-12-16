import Foundation

struct FeatureFlag {
    let name: String
    let title: String
    let requiresRelaunch: Bool

    static let all: [FeatureFlag] = []
}

struct FeatureFlagsStore {

    private static let keyPrefix = "kTBAFeatureFlag."

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func isEnabled(_ flag: FeatureFlag) -> Bool {
        defaults.bool(forKey: Self.key(for: flag))
    }

    func setEnabled(_ enabled: Bool, for flag: FeatureFlag) {
        defaults.set(enabled, forKey: Self.key(for: flag))
    }

    func pruneRetiredFlags(keeping flags: [FeatureFlag] = FeatureFlag.all) {
        let live = Set(flags.map(Self.key(for:)))
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix(Self.keyPrefix) && !live.contains(key) {
            defaults.removeObject(forKey: key)
        }
    }

    private static func key(for flag: FeatureFlag) -> String {
        keyPrefix + flag.name
    }
}
