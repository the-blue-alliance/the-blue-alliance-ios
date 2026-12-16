import Foundation

// https://github.com/the-blue-alliance/the-blue-alliance/blob/364d6da2f3fc464deef5ba580ea37b6cd2816c4a/consts/model_type.py
public enum MyTBAModelType: Int, Codable, Sendable {
    case event
    case team
    case match
    case eventTeam
    case district
    case districtTeam
    case award
    case media

    // Must match the ENABLED_*_NOTIFICATIONS sets in TBA's notification_type.py.
    public var notificationTypes: [NotificationType] {
        switch self {
        case .event:
            return [
                .upcomingMatch, .matchScore, .levelStarting, .allianceSelection, .awards,
                .scheduleUpdated, .matchVideo,
            ]
        case .team:
            return [.upcomingMatch, .matchScore, .allianceSelection, .awards, .matchVideo]
        case .match:
            return [.upcomingMatch, .matchScore, .matchVideo]
        case .eventTeam, .district, .districtTeam, .award, .media:
            return []
        }
    }
}

public protocol MyTBAResponse: Codable, Sendable {}

public struct MyTBABaseResponse: MyTBAResponse {
    public var code: Int
    public var message: String

    enum CodingKeys: String, CodingKey {
        case code
        case message
    }

    public var error: MyTBAError? {
        if code >= 400 {
            return MyTBAError.error(code, message)
        }
        return nil
    }
}

public struct MyTBAModelID: Hashable, Sendable {
    public let modelType: MyTBAModelType
    public let modelKey: String

    public init(modelType: MyTBAModelType, modelKey: String) {
        self.modelType = modelType
        self.modelKey = modelKey
    }
}

// Anything that names a myTBA model, so the stores can be queried with the model
// itself rather than its ID.
public protocol MyTBAModelIdentifiable {
    var myTBAModelID: MyTBAModelID { get }
}

extension MyTBAModelID: MyTBAModelIdentifiable {
    public var myTBAModelID: MyTBAModelID { self }
}

// Models for Favorite/Subscription
public protocol MyTBAModel: Codable, Sendable, Identifiable where ID == MyTBAModelID {

    static var arrayKey: String { get }

    var modelKey: String { get set }
    var modelType: MyTBAModelType { get set }
}

extension MyTBAModel {
    public var id: MyTBAModelID { MyTBAModelID(modelType: modelType, modelKey: modelKey) }
}
