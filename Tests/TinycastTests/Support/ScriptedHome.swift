import Foundation
import Synchronization

@testable import Tinycast

/// A home that answers as Home Assistant does, for one lamp in one room.
final class ScriptedHome: HomeSocket {
    struct State {
        var token = "good"
        var refusesCalls = false
        var staysQuiet = false
        var lamp = "off"
        var name = "Cottage"
        var sent: [JSONValue] = []
        var isClosed = false
    }

    let state = Mutex(State())
    private let inbox = AsyncThrowingStream<Data, any Error>.makeStream()

    init() { reply(#"{"type":"auth_required"}"#) }

    func reply(_ text: String) { inbox.continuation.yield(Data(text.utf8)) }

    func drop() { inbox.continuation.finish(throwing: HomeError.lost) }

    func receive() async throws -> Data {
        var iterator = inbox.stream.makeAsyncIterator()
        guard let data = try await iterator.next() else { throw HomeError.lost }
        return data
    }

    func close() {
        state.withLock { $0.isClosed = true }
        drop()
    }

    func lampEvent(_ value: String) -> String {
        """
        {"id":1,"type":"event","event":{"data":{"entity_id":"light.lamp","new_state":\
        {"entity_id":"light.lamp","state":"\(value)","attributes":{}}}}}
        """
    }

    func send(_ text: String) async throws {
        let message = JSONValue(data: Data(text.utf8))?.objectValue ?? [:]
        let now = state.withLock {
            $0.sent.append(.object(message))
            return $0
        }
        let id = message["id"]?.intValue ?? 0
        func answer(_ result: String) { reply(#"{"id":\#(id),"type":"result","success":true,"result":\#(result)}"#) }
        switch message["type"]?.stringValue {
        case "auth":
            let accepted = message["access_token"]?.stringValue == now.token
            reply(accepted ? #"{"type":"auth_ok"}"# : #"{"type":"auth_invalid"}"#)
        case "config/area_registry/list": answer(#"[{"area_id":"den","name":"Den"}]"#)
        case "config/device_registry/list": answer("[]")
        case "get_config": answer(#"{"location_name":"\#(now.name)"}"#)
        case "config/entity_registry/list_for_display":
            answer(#"{"entities":[{"ei":"light.lamp","ai":"den"}]}"#)
        case "get_states":
            answer(#"[{"entity_id":"light.lamp","state":"\#(now.lamp)","attributes":{}}]"#)
        case "call_service":
            if now.refusesCalls {
                reply(#"{"id":\#(id),"type":"result","success":false,"error":{"message":"No bulb"}}"#)
            } else {
                answer("{}")
                if !now.staysQuiet {
                    reply(lampEvent(message["service"] == .string("turn_on") ? "on" : "off"))
                }
            }
        default: answer("null")
        }
    }

    var sentTypes: [String] {
        state.withLock { $0.sent.compactMap { $0.objectValue?["type"]?.stringValue } }
    }
}
