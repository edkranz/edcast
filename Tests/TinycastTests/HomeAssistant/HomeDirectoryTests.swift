import Foundation
import Testing

@testable import Tinycast

@Suite struct HomeDirectoryTests {
    private static func json(_ text: String) -> JSONValue { JSONValue(data: Data(text.utf8))! }

    private static let home = HomeDirectory(
        areas: json(
            """
            [{"area_id":"lounge","name":"Lounge","temperature_entity_id":"sensor.lounge_temp"},
             {"area_id":"attic","name":"Attic"},{"area_id":"empty","name":"Empty"}]
            """),
        devices: json(#"[{"id":"d1","area_id":"lounge"},{"id":"d2","area_id":null}]"#),
        registry: json(
            """
            {"entity_categories":{"0":"config"},"entities":[
             {"ei":"light.lamp","di":"d1"},{"ei":"light.moved","di":"d1","ai":"attic"},
             {"ei":"sensor.lounge_temp","di":"d1"},{"ei":"switch.led","di":"d1","ec":0},
             {"ei":"switch.hidden","di":"d1","hb":true},{"ei":"switch.loose","di":"d2"}]}
            """),
        states: json(
            """
            [{"entity_id":"sensor.lounge_temp","state":"21.46",
              "attributes":{"friendly_name":"Lounge Temperature","unit_of_measurement":"°C"}},
             {"entity_id":"light.lamp","state":"on","attributes":{"friendly_name":"Lamp"}},
             {"entity_id":"light.moved","state":"off","attributes":{}},
             {"entity_id":"switch.led","state":"on","attributes":{}},
             {"entity_id":"switch.hidden","state":"on","attributes":{}},
             {"entity_id":"switch.loose","state":"off","attributes":{"friendly_name":"Heater"}},
             {"entity_id":"scene.film","state":"unknown","attributes":{"friendly_name":"Film"}},
             {"entity_id":"sensor.sun","state":"5","attributes":{}},
             {"entity_id":"sun.sun","state":"above_horizon","attributes":{}}]
            """))

    @Test func roomsHoldWhatTheirDevicesDo() {
        #expect(
            Self.home.rooms.map(\.id)
                == ["attic", "lounge", HomeDirectory.routinesID, HomeDirectory.unassignedID])
        #expect(Self.home.room(id: "lounge")?.entities.map(\.id) == ["light.lamp", "sensor.lounge_temp"])
        #expect(Self.home.room(id: "lounge")?.temperature?.state == "21.46")
        #expect(Self.home.room(id: HomeDirectory.routinesID)?.entities.map(\.name) == ["Film"])
    }

    /// An entity's own area beats its device's.
    @Test func anEntityMovedOutOfItsDevicesRoomIsWhereItWasPut() {
        #expect(Self.home.room(id: "attic")?.entities.map(\.name) == ["Moved"])
    }

    @Test func settingsAndHiddenEntitiesAreLeftOut() {
        #expect(Self.home.entity(id: "switch.led") == nil)
        #expect(Self.home.entity(id: "switch.hidden") == nil)
        #expect(Self.home.room(id: HomeDirectory.unassignedID)?.entities.map(\.id) == ["switch.loose"])
    }

    @Test func anEventMovesOnlyWhatItNames() {
        var home = Self.home
        home.apply(.updated(HomeEntity(id: "light.lamp", state: "off")))
        #expect(home.room(id: "lounge")?.entities.first?.state == "off")
        home.apply(.updated(HomeEntity(id: "switch.hidden", state: "off")))
        #expect(home.entity(id: "switch.hidden") == nil)
        home.apply(.removed("light.moved"))
        #expect(home.room(id: "attic") == nil)
    }

    @Test(arguments: [
        ("lou lamp", ["light.lamp"]), ("LAMP", ["light.lamp"]), ("lounge", ["light.lamp", "sensor.lounge_temp"]),
        ("lamp attic", []), ("", [])
    ] as [(String, [String])])
    func aSearchReadsRoomAndNameTogether(_ query: String, _ expected: [String]) {
        #expect(HomeDirectory.matches(query, in: Self.home.rooms).map(\.entity.id) == expected)
    }

    // MARK: Address

    @Test(arguments: [
        ("homeassistant.local", "ws://homeassistant.local:8123/api/websocket"),
        ("homeassistant.local:8123/", "ws://homeassistant.local:8123/api/websocket"),
        (" 192.168.1.20:8123 ", "ws://192.168.1.20:8123/api/websocket"),
        ("http://ha.lan/", "ws://ha.lan/api/websocket"),
        ("ha.example.com", "wss://ha.example.com/api/websocket"),
        ("https://example.com/home/?x=1#y", "wss://example.com/home/api/websocket")
    ])
    func anAddressIsReadHoweverItIsTyped(_ typed: String, _ expected: String) throws {
        #expect(try #require(HomeAddress(typed)).webSocketURL.absoluteString == expected)
    }

    @Test(arguments: ["", "  ", "ftp://ha.local", "http://"])
    func whatIsNoAddressIsRefused(_ typed: String) {
        #expect(HomeAddress(typed) == nil)
    }

    @Test(arguments: [
        ("http://ha.example.com", true), ("http://203.0.113.9:8123", true), ("https://ha.example.com", false),
        ("http://10.0.0.4", false), ("http://100.100.1.1", false), ("http://ha.local", false),
        ("http://ha.home.arpa", false)
    ])
    func aTokenNeverCrossesTheInternetInTheClear(_ typed: String, _ exposed: Bool) throws {
        #expect(try #require(HomeAddress(typed)).isExposed == exposed)
    }
}
