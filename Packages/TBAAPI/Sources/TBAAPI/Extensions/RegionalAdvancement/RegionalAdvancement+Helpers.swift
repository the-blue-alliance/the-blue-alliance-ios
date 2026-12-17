import Foundation

extension RegionalAdvancement {

    public static let firstYear = 2025

    public var statusText: String? {
        switch cmpStatus {
        case .preQualified:
            return "Pre-Qualified"
        case .eventQualified:
            return qualifyingAwardName ?? "Event Qualified"
        case .poolQualified:
            return qualifyingPoolWeek.map { "Week \($0) Pool" } ?? "Pool Qualified"
        case .declined:
            return "Declined"
        case .notInvited:
            return nil
        }
    }
}
