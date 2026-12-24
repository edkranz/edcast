import Foundation
import Synchronization
import Testing

@testable import Tinycast

/// A home that answers as Home Assistant does, for one lamp in one room.
private final class ScriptedHome: HomeSocket {
    struct State {
        var token = "good"
        var refusesCalls = false
        var staysQuiet = false
        var lamp = "off"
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

@MainActor
@Suite struct HomeStoreTests {
    private final class Homes {
        var made: [ScriptedHome] = []
        var token: String? = "good"
        var configure: (ScriptedHome) -> Void = { _ in }
    }

    private let homes = Homes()

    private func makeStore(linger: Duration = .seconds(60), anticipation: Duration = .seconds(60)) -> HomeStore {
        HomeStore(
            loadCredentials: { [homes] in
                homes.token.map { HomeCredentials(address: HomeAddress("ha.local")!, token: $0) }
            },
            makeSocket: { [homes] _ in
                let home = ScriptedHome()
                homes.configure(home)
                homes.made.append(home)
                return home
            },
            timing: .init(linger: linger, connect: .seconds(5), anticipation: anticipation))
    }

    /// Polled, because the answers arrive through real suspensions.
    private func until(_ condition: () -> Bool) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }

    private func lamp(_ store: HomeStore) -> HomeEntity { store.directory.entity(id: "light.lamp")! }

    @Test func withoutATokenNothingIsContacted() {
        homes.token = nil
        let store = makeStore()
        store.open()
        #expect(store.phase == .notSetUp)
        #expect(homes.made.isEmpty)
    }

    @Test func itSignsInAndFillsTheRooms() async {
        let store = makeStore()
        store.open()
        await until { store.phase == .ready }
        #expect(store.directory.rooms.map(\.name) == ["Den"])
        #expect(homes.made[0].sentTypes.prefix(2) == ["auth", "subscribe_events"])
    }

    /// Home Assistant drops a connection whose message numbers go backwards.
    @Test func messagesGoOutInOrder() async {
        let store = makeStore()
        store.open()
        await until { store.phase == .ready }
        let ids = homes.made[0].state.withLock { $0.sent.compactMap { $0.objectValue?["id"]?.intValue } }
        #expect(ids == ids.sorted())
        #expect(ids.count == 5)
    }

    @Test func aRefusedTokenIsSaidSo() async {
        homes.token = "bad"
        let store = makeStore()
        store.open()
        await until { store.phase == .failed(.refusedToken) }
        #expect(homes.made.count == 1)
    }

    @Test func aPressShowsAtOnceAndTheHomeConfirms() async throws {
        let store = makeStore()
        store.open()
        await until { store.phase == .ready }
        async let done: Void = store.perform(.turnOn, on: [lamp(store)])
        try await done
        #expect(lamp(store).state == "on")
        homes.made[0].reply(homes.made[0].lampEvent("off"))
        await until { lamp(store).state == "off" }
    }

    @Test func aRefusedPressIsTakenBack() async {
        homes.configure = { $0.state.withLock { $0.refusesCalls = true } }
        let store = makeStore()
        store.open()
        await until { store.phase == .ready }
        await #expect(throws: HomeError.declined("No bulb")) {
            try await store.perform(.turnOn, on: [lamp(store)])
        }
        #expect(lamp(store).state == "off")
    }

    @Test func aPressTheHomeNeverConfirmsIsTakenBack() async throws {
        homes.configure = { $0.state.withLock { $0.staysQuiet = true } }
        let store = makeStore(anticipation: .milliseconds(100))
        store.open()
        await until { store.phase == .ready }
        try await store.perform(.turnOn, on: [lamp(store)])
        #expect(lamp(store).state == "on")
        await until { lamp(store).state == "off" }
    }

    @Test func aDroppedConnectionIsMadeAgainWhileTheScreenIsUp() async {
        let store = makeStore()
        store.open()
        await until { store.phase == .ready }
        homes.made[0].drop()
        await until { homes.made.count == 2 && store.phase == .ready }
    }

    @Test func closingTheScreenEndsTheConnectionAfterAWhile() async {
        let store = makeStore(linger: .milliseconds(50))
        store.open()
        await until { store.phase == .ready }
        store.close()
        await until { homes.made[0].state.withLock { $0.isClosed } }
        #expect(homes.made.count == 1)
        store.open()
        await until { store.phase == .ready }
        #expect(homes.made.count == 2)
    }

    @Test func aNewTokenIsUsedOnTheNextOpen() async {
        let store = makeStore()
        store.open()
        await until { store.phase == .ready }
        homes.token = nil
        store.open()
        #expect(store.phase == .notSetUp)
        #expect(store.directory.rooms.isEmpty)
    }
}
