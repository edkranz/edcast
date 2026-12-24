import Foundation

/// What one entity can be told, before it becomes a service call.
enum HomeCommand: Equatable, Sendable {
    case turnOn, turnOff
    case press
    case open, close, stop
    case lock, unlock
    case start, pause, dock
    case play, next, previous
    case level(Double)
    case option(String)
    case white(kelvin: Int)
    case color(String)
}

/// One `call_service` message's worth.
struct HomeServiceCall: Equatable, Sendable {
    let domain: String
    let service: String
    let entityIDs: [String]
    var data: [String: JSONValue] = [:]
}

extension HomeEntity {
    /// What ↵ does, read from its state; nil when there is nothing to do.
    var primaryCommand: HomeCommand? {
        guard isAvailable else { return nil }
        switch kind {
        case .light, .toggle, .fan, .humidifier, .siren, .inputBoolean, .automation:
            return state == "on" ? .turnOff : .turnOn
        case .climate, .waterHeater:
            return state == "off" ? .turnOn : .turnOff
        case .cover, .valve:
            return switch state {
            case "opening": supports(8) ? .stop : .close
            case "closing": supports(8) ? .stop : .open
            case "closed": .open
            default: .close
            }
        case .lock: return state == "locked" || state == "locking" ? .unlock : .lock
        case .mediaPlayer:
            return switch state {
            case "off", "standby": .turnOn
            case "playing": .pause
            default: .play
            }
        case .vacuum, .lawnMower:
            return state == "cleaning" || state == "mowing" ? .dock : .start
        case .scene, .script, .button, .inputButton: return .press
        case .select, .inputSelect, .number, .inputNumber, .sensor, .binarySensor, .other: return nil
        }
    }

    /// Every state-changing command its ⌘K offers, the primary one first and never twice.
    var commands: [HomeCommand] {
        guard isAvailable, let primaryCommand else { return [] }
        let others: [HomeCommand] =
            switch kind {
            case .cover, .valve: [.open, .close] + (supports(8) ? [.stop] : [])
            case .mediaPlayer:
                state == "off" ? [] : [.next, .previous] + (supports(256) ? [.turnOff] : [])
            case .vacuum: [.start, .pause, .dock]
            case .lawnMower: [.start, .pause, .dock]
            default: []
            }
        return [primaryCommand] + others.filter { $0 != primaryCommand }
    }

    /// Opening the house up is never one stray ↵ away.
    func needsConfirmation(_ command: HomeCommand) -> Bool {
        switch command {
        case .unlock: true
        case .open: ["garage", "gate", "door"].contains(deviceClass)
        case .level(let value): needsConfirmation(.open) && state == "closed" && value > 0
        default: false
        }
    }

    func call(for command: HomeCommand) -> HomeServiceCall? {
        switch command {
        case .turnOn: return turnOnCall
        case .turnOff:
            if kind == .climate, !supports(128) {
                return service("set_hvac_mode", ["hvac_mode": .string("off")])
            }
            return service("turn_off")
        case .press:
            return service(kind == .scene || kind == .script ? "turn_on" : "press")
        case .open: return service(kind == .valve ? "open_valve" : "open_cover")
        case .close: return service(kind == .valve ? "close_valve" : "close_cover")
        case .stop: return service(kind == .valve ? "stop_valve" : "stop_cover")
        case .lock: return service("lock")
        case .unlock: return service("unlock")
        case .start: return service(kind == .lawnMower ? "start_mowing" : "start")
        case .pause: return service(kind == .mediaPlayer ? "media_pause" : "pause")
        case .dock: return service(kind == .lawnMower ? "dock" : "return_to_base")
        case .play: return service("media_play")
        case .next: return service("media_next_track")
        case .previous: return service("media_previous_track")
        case .white(let kelvin):
            return service("turn_on", ["color_temp_kelvin": .number(Double(kelvin))])
        case .color(let name): return service("turn_on", ["color_name": .string(name)])
        case .option(let option):
            return kind == .climate
                ? service("set_hvac_mode", ["hvac_mode": .string(option)])
                : service("select_option", ["option": .string(option)])
        case .level(let value): return levelCall(value)
        }
    }

    private var turnOnCall: HomeServiceCall {
        guard kind == .climate, !supports(256) else { return service("turn_on") }
        let mode = ["heat_cool", "auto", "heat", "cool"].first(where: options.contains)
        return service(
            "set_hvac_mode", ["hvac_mode": .string(mode ?? options.first { $0 != "off" } ?? "auto")])
    }

    private func levelCall(_ value: Double) -> HomeServiceCall? {
        guard let level = HomeLevel(self) else { return nil }
        let value = level.clamped(value)
        return switch level.kind {
        case .brightness: service("turn_on", ["brightness_pct": .number(value)])
        case .position:
            service(kind == .valve ? "set_valve_position" : "set_cover_position", ["position": .number(value)])
        case .speed: service("set_percentage", ["percentage": .number(value.rounded())])
        case .volume: service("volume_set", ["volume_level": .number(value / 100)])
        case .temperature: service("set_temperature", ["temperature": .number(value)])
        case .humidity: service("set_humidity", ["humidity": .number(value)])
        case .number: service("set_value", ["value": .number(value)])
        }
    }

    private func service(_ name: String, _ data: [String: JSONValue] = [:]) -> HomeServiceCall {
        HomeServiceCall(domain: domain, service: name, entityIDs: [id], data: data)
    }

    /// How it will read once the command lands, so the row answers the key and not the network.
    func anticipating(_ command: HomeCommand) -> HomeEntity {
        var copy = self
        switch command {
        case .turnOn where kind != .climate && kind != .mediaPlayer && kind != .waterHeater:
            copy.state = "on"
        case .turnOff: copy.state = "off"
        case .open: copy.state = "opening"
        case .close: copy.state = "closing"
        case .lock: copy.state = "locking"
        case .unlock: copy.state = "unlocking"
        case .play: copy.state = "playing"
        case .pause: copy.state = "paused"
        case .option(let option): copy.state = option
        case .white, .color: copy.state = "on"
        case .level(let value): copy.anticipate(level: value)
        case .turnOn, .press, .stop, .start, .dock, .next, .previous: break
        }
        return copy
    }

    private mutating func anticipate(level value: Double) {
        guard let level = HomeLevel(self) else { return }
        let value = level.clamped(value)
        switch level.kind {
        case .brightness:
            state = value > 0 ? "on" : "off"
            attributes["brightness"] = .number((value / 100 * 255).rounded())
        case .speed:
            state = value > 0 ? "on" : "off"
            attributes["percentage"] = .number(value)
        case .position: attributes["current_position"] = .number(value)
        case .volume: attributes["volume_level"] = .number(value / 100)
        case .temperature: attributes["temperature"] = .number(value)
        case .humidity: attributes["humidity"] = .number(value)
        case .number: state = String(value)
        }
    }
}
