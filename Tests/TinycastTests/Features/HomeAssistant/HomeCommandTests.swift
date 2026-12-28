import Foundation
import Testing

@testable import Tinycast

@Suite struct HomeCommandTests {
    private static func entity(
        _ id: String, _ state: String, _ attributes: [String: JSONValue] = [:]
    ) -> HomeEntity {
        HomeEntity(id: id, state: state, attributes: attributes)
    }

    @Test(arguments: [
        ("light.a", "on", 0, "turn_off"), ("light.a", "off", 0, "turn_on"), ("switch.a", "off", 0, "turn_on"),
        ("cover.a", "closed", 0, "open_cover"), ("cover.a", "open", 0, "close_cover"),
        ("cover.a", "opening", 8, "stop_cover"), ("cover.a", "opening", 0, "close_cover"),
        ("lock.a", "locked", 0, "unlock"), ("lock.a", "unlocked", 0, "lock"),
        ("media_player.a", "playing", 0, "media_pause"), ("media_player.a", "paused", 0, "media_play"),
        ("vacuum.a", "docked", 0, "start"), ("vacuum.a", "cleaning", 0, "return_to_base"),
        ("scene.a", "unknown", 0, "turn_on"), ("button.a", "unknown", 0, "press"),
        ("climate.a", "heat", 128, "turn_off"), ("climate.a", "heat", 0, "set_hvac_mode")
    ] as [(String, String, Double, String)])
    func returnDoesTheObviousThing(_ id: String, _ state: String, _ features: Double, _ service: String) {
        let entity = Self.entity(id, state, ["supported_features": .number(features)])
        let call = entity.primaryCommand.flatMap(entity.call(for:))
        #expect(call?.service == service)
        #expect(call?.domain == entity.domain)
        #expect(call?.entityIDs == [id])
    }

    @Test(arguments: [("light.a", "unavailable"), ("sensor.a", "21"), ("binary_sensor.a", "on")])
    func nothingIsOfferedWhereNothingCanBeDone(_ id: String, _ state: String) {
        #expect(Self.entity(id, state).primaryCommand == nil)
        #expect(Self.entity(id, state).commands.isEmpty)
    }

    @Test func openingTheHouseUpIsAskedAboutFirst() {
        #expect(Self.entity("lock.a", "locked").needsConfirmation(.unlock))
        #expect(!Self.entity("lock.a", "unlocked").needsConfirmation(.lock))
        let garage = Self.entity(
            "cover.a", "closed",
            [
                "device_class": .string("garage"), "current_position": .number(0),
                "supported_features": .number(15)
            ])
        #expect(garage.needsConfirmation(.open))
        #expect(garage.needsConfirmation(.level(10)))
        #expect(!garage.needsConfirmation(.close))
        #expect(!Self.entity("cover.a", "closed").needsConfirmation(.open))
    }

    // MARK: Levels

    private static let lamp = entity(
        "light.a", "on",
        ["brightness": .number(128), "supported_color_modes": .array([.string("brightness")])])

    @Test func anArrowMovesBrightnessByTenths() throws {
        let level = try #require(HomeLevel(Self.lamp))
        #expect(level.value == 50)
        #expect(level.stepped(1) == 60)
        #expect(
            Self.lamp.call(for: .level(60))
                == HomeServiceCall(
                    domain: "light", service: "turn_on", entityIDs: ["light.a"],
                    data: ["brightness_pct": .number(60)]))
    }

    /// Two quick presses must add up before the home has answered the first.
    @Test func aSecondPressStartsWhereTheFirstLeftOff() throws {
        let after = Self.lamp.anticipating(.level(60))
        #expect(try #require(HomeLevel(after)).stepped(1) == 70)
        let off = Self.lamp.anticipating(.level(0))
        #expect(off.state == "off")
        #expect(try #require(HomeLevel(off)).stepped(1) == 10)
    }

    @Test func aThermostatKeepsToItsOwnStepsAndLimits() throws {
        let thermostat = Self.entity(
            "climate.a", "heat",
            [
                "temperature": .number(29.5), "min_temp": .number(7), "max_temp": .number(30),
                "target_temp_step": .number(0.5)
            ])
        let level = try #require(HomeLevel(thermostat))
        #expect(level.stepped(1) == 30)
        #expect(try #require(HomeLevel(thermostat.anticipating(.level(30)))).stepped(1) == 30)
        #expect(level.stepped(-1) == 29)
    }

    @Test func aPlainSwitchOrAnOnOffLightHasNothingToTurn() {
        #expect(HomeLevel(Self.entity("switch.a", "on")) == nil)
        let plain = Self.entity("light.a", "on", ["supported_color_modes": .array([.string("onoff")])])
        #expect(HomeLevel(plain) == nil)
    }
}
