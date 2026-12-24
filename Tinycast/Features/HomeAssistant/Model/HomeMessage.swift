import Foundation

enum HomeStateChange: Equatable, Sendable {
    case updated(HomeEntity)
    case removed(String)
}

/// What Home Assistant's WebSocket says. See docs/features/home-assistant.md#the-connection.
enum HomeMessage: Equatable, Sendable {
    case authRequired
    case authOK
    case authInvalid
    case result(id: Int, value: JSONValue)
    case failure(id: Int, message: String)
    case change(HomeStateChange)
    case pong(id: Int)
    case other

    /// Off the main actor: a large home's first answer is megabytes.
    @concurrent
    nonisolated static func parse(_ data: Data) async -> [HomeMessage] {
        switch JSONValue(data: data) {
        case .array(let batch): batch.map(HomeMessage.init)
        case let value?: [HomeMessage(value)]
        case nil: []
        }
    }

    init(_ value: JSONValue) {
        let object = value.objectValue ?? [:]
        let id = object["id"]?.intValue
        switch (object["type"]?.stringValue, id) {
        case ("auth_required", _): self = .authRequired
        case ("auth_ok", _): self = .authOK
        case ("auth_invalid", _): self = .authInvalid
        case ("pong", let id?): self = .pong(id: id)
        case ("result", let id?):
            if object["success"]?.boolValue == true {
                self = .result(id: id, value: object["result"] ?? .null)
            } else {
                let message = object["error"]?.objectValue?["message"]?.stringValue
                self = .failure(id: id, message: message ?? "")
            }
        case ("event", _):
            let data = object["event"]?.objectValue?["data"]?.objectValue ?? [:]
            if let state = data["new_state"], let entity = HomeEntity(state: state) {
                self = .change(.updated(entity))
            } else if let entityID = data["entity_id"]?.stringValue {
                self = .change(.removed(entityID))
            } else {
                self = .other
            }
        default: self = .other
        }
    }
}

extension HomeEntity {
    init?(state value: JSONValue) {
        guard let object = value.objectValue, let id = object["entity_id"]?.stringValue,
            let state = object["state"]?.stringValue
        else { return nil }
        self.init(id: id, state: state, attributes: object["attributes"]?.objectValue ?? [:])
    }
}

extension HomeServiceCall {
    var payload: [String: JSONValue] {
        var payload: [String: JSONValue] = [
            "domain": .string(domain), "service": .string(service),
            "target": .object(["entity_id": .array(entityIDs.map(JSONValue.string))])
        ]
        if !data.isEmpty { payload["service_data"] = .object(data) }
        return payload
    }
}
