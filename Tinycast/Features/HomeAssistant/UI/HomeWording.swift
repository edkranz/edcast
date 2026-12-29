import Foundation

/// Home Assistant's states and Tinycast's commands, in the user's language.
enum HomeWording {
    static func name(_ room: HomeRoom) -> String { name(room.kind, room.name) }

    static func name(_ room: HomeOutline.Room) -> String { name(room.kind, room.name) }

    private static func name(_ kind: HomeRoom.Kind, _ name: String) -> String {
        switch kind {
        case .area: name
        case .routines: String(localized: "Scenes & Automations")
        case .unassigned: String(localized: "Other Devices")
        }
    }

    /// Where a device is: its room, and its home when there are several.
    static func place(room: HomeRoom, home: String?) -> String {
        [name(room), home].compactMap(\.self).joined(separator: " · ")
    }

    static func place(room: HomeOutline.Room, home: String?) -> String {
        [name(room), home].compactMap(\.self).joined(separator: " · ")
    }

    static func symbol(_ room: HomeRoom) -> String { symbol(room.kind) }

    static func symbol(_ kind: HomeRoom.Kind) -> String {
        switch kind {
        case .area: "door.left.hand.closed"
        case .routines: "sparkles"
        case .unassigned: "square.grid.2x2.fill"
        }
    }

    static func detail(_ room: HomeRoom) -> String {
        var parts: [String] = []
        let lit = room.lights.count(where: \.isActive)
        if lit > 0 { parts.append(String(localized: "\(lit) lights on")) }
        if let temperature = room.temperature { parts.append(state(temperature)) }
        return parts.joined(separator: " · ")
    }

    // MARK: - Entities

    static func symbol(_ entity: HomeEntity) -> String {
        switch entity.kind {
        case .light: "lightbulb.fill"
        case .toggle, .inputBoolean: entity.deviceClass == "outlet" ? "powerplug.fill" : "switch.2"
        case .fan: "fan.fill"
        case .cover:
            switch entity.deviceClass {
            case "garage": "door.garage.closed"
            case "gate", "door": "door.left.hand.closed"
            default: "blinds.vertical.closed"
            }
        case .climate: "thermometer.medium"
        case .mediaPlayer: "hifispeaker.fill"
        case .lock: entity.isActive ? "lock.open.fill" : "lock.fill"
        case .vacuum: "circle.dotted.circle"
        case .lawnMower: "leaf.fill"
        case .humidifier: "humidifier.fill"
        case .waterHeater: "drop.fill"
        case .valve: "spigot.fill"
        case .siren: "light.beacon.max.fill"
        case .scene: "sparkles"
        case .script: "scroll.fill"
        case .automation: "gearshape.2.fill"
        case .button, .inputButton: "button.programmable"
        case .select, .inputSelect: "list.bullet"
        case .number, .inputNumber: "number"
        case .binarySensor, .sensor, .other: "sensor.fill"
        }
    }

    static func state(_ entity: HomeEntity) -> String {
        guard entity.isAvailable else { return String(localized: "Unavailable") }
        guard entity.state != "unknown" else { return "" }
        switch entity.kind {
        case .scene, .button, .inputButton: return ""
        case .script: return entity.isActive ? word("on") : ""
        case .sensor:
            guard let number = Double(entity.state) else { return word(entity.state) }
            let shown = number.formatted(.number.precision(.fractionLength(0...1)))
            return entity.unit.map { $0.hasPrefix("°") || $0 == "%" ? shown + $0 : "\(shown) \($0)" } ?? shown
        case .binarySensor: return sensed(entity)
        case .select, .inputSelect: return entity.state
        case .number, .inputNumber:
            return HomeLevel(entity).flatMap { level in level.value.map { value($0, level, entity) } }
                ?? entity.state
        default:
            let state = word(entity.state)
            guard entity.isActive || entity.kind == .mediaPlayer, let level = HomeLevel(entity),
                let number = level.value, !(entity.kind == .mediaPlayer && !entity.isActive)
            else { return state }
            return "\(state) · \(value(number, level, entity))"
        }
    }

    /// Name and state together, for the pill.
    static func report(_ entity: HomeEntity) -> String {
        let state = state(entity)
        return state.isEmpty ? entity.name : "\(entity.name) · \(state)"
    }

    static func value(_ value: Double, _ level: HomeLevel, _ entity: HomeEntity) -> String {
        let shown = value.formatted(.number.precision(.fractionLength(0...2)))
        if level.isPercentage { return shown + "%" }
        if level.kind == .temperature { return shown + "°" }
        return entity.unit.map { "\(shown) \($0)" } ?? shown
    }

    private static func sensed(_ entity: HomeEntity) -> String {
        switch entity.deviceClass {
        case "door", "window", "garage_door", "opening": word(entity.isActive ? "open" : "closed")
        case "motion", "occupancy", "presence", "smoke", "gas", "moisture", "sound", "vibration":
            if entity.isActive {
                String(localized: "Detected")
            } else {
                String(localized: "home-sensor-clear", defaultValue: "Clear")
            }
        case "lock": word(entity.isActive ? "unlocked" : "locked")
        default: word(entity.state)
        }
    }

    /// The states Home Assistant defines; anything else is an integration's own word, shown as sent.
    static func word(_ state: String) -> String {
        switch state {
        case "on": String(localized: "On")
        case "off": String(localized: "Off")
        case "open": String(localized: "home-state-open", defaultValue: "Open")
        case "closed": String(localized: "Closed")
        case "opening": String(localized: "Opening…")
        case "closing": String(localized: "Closing…")
        case "locked": String(localized: "Locked")
        case "unlocked": String(localized: "Unlocked")
        case "locking": String(localized: "Locking…")
        case "unlocking": String(localized: "Unlocking…")
        case "jammed": String(localized: "Jammed")
        case "playing": String(localized: "Playing")
        case "paused": String(localized: "Paused")
        case "idle": String(localized: "Idle")
        case "standby": String(localized: "Standby")
        case "heat": String(localized: "Heating")
        case "cool": String(localized: "Cooling")
        case "heat_cool": String(localized: "Heating & Cooling")
        case "auto": String(localized: "Automatic")
        case "dry": String(localized: "Drying")
        case "fan_only": String(localized: "Fan Only")
        case "cleaning": String(localized: "Cleaning")
        case "docked": String(localized: "Docked")
        case "returning": String(localized: "Returning")
        case "mowing": String(localized: "Mowing")
        default: state.replacingOccurrences(of: "_", with: " ").capitalizedFirstLetter
        }
    }

    // MARK: - Commands

    static func title(_ command: HomeCommand, _ entity: HomeEntity) -> String {
        switch command {
        case .turnOn: String(localized: "Turn On")
        case .turnOff: String(localized: "Turn Off")
        case .press:
            switch entity.kind {
            case .scene: String(localized: "Activate Scene")
            case .script: String(localized: "Run Script")
            default: String(localized: "Press")
            }
        case .open: String(localized: "Open")
        case .close: String(localized: "Close")
        case .stop: String(localized: "Stop")
        case .lock: String(localized: "Lock")
        case .unlock: String(localized: "Unlock")
        case .start: String(localized: "home-start", defaultValue: "Start")
        case .pause: String(localized: "Pause")
        case .dock: String(localized: "Return to Dock")
        case .play: String(localized: "Play")
        case .next: String(localized: "Next Track")
        case .previous: String(localized: "Previous Track")
        case .level(let number):
            HomeLevel(entity).map { String(localized: "Set to \(value(number, $0, entity))") } ?? ""
        case .option(let option): entity.kind == .climate ? word(option) : option
        case .white(let kelvin):
            switch kelvin {
            case ..<3200: String(localized: "Warm White")
            case ..<5000: String(localized: "Neutral White")
            default: String(localized: "Cool White")
            }
        case .color(let name): color(name)
        }
    }

    static func symbol(_ command: HomeCommand) -> String {
        switch command {
        case .turnOn, .turnOff: "power"
        case .press: "play.circle"
        case .open: "arrow.up"
        case .close: "arrow.down"
        case .stop: "stop.fill"
        case .lock: "lock"
        case .unlock: "lock.open"
        case .start, .play: "play.fill"
        case .pause: "pause.fill"
        case .dock: "house"
        case .next: "forward.fill"
        case .previous: "backward.fill"
        case .level: "dial.low"
        case .option: "circle"
        case .white: "sun.max"
        case .color: "paintpalette"
        }
    }

    private static func color(_ name: String) -> String {
        switch name {
        case "red": String(localized: "Red")
        case "orange": String(localized: "Orange")
        case "yellow": String(localized: "Yellow")
        case "green": String(localized: "Green")
        case "blue": String(localized: "Blue")
        case "purple": String(localized: "Purple")
        case "pink": String(localized: "Pink")
        default: name
        }
    }

    static func question(_ command: HomeCommand, _ entity: HomeEntity) -> String {
        command == .unlock
            ? String(localized: "Unlock \(entity.name)?") : String(localized: "Open \(entity.name)?")
    }

    // MARK: - Failures

    static func phase(_ phase: HomeStore.Phase) -> String {
        switch phase {
        case .connecting: String(localized: "Connecting…")
        case .failed(let error): failure(error)
        case .notSetUp, .ready: ""
        }
    }

    static func failure(_ error: HomeError) -> String {
        switch error {
        case .unreachable: String(localized: "Can’t reach Home Assistant")
        case .needsHTTPS: String(localized: "This address needs https")
        case .refusedToken: String(localized: "Home Assistant refused the access token")
        case .lost: String(localized: "Lost the connection to Home Assistant")
        case .declined(let reason):
            reason.isEmpty ? String(localized: "Home Assistant couldn’t do that") : reason
        }
    }

    static func advice(_ error: HomeError) -> String? {
        switch error {
        case .unreachable(isLocal: true):
            String(
                localized: """
                    Check that this Mac is on your home network, and that Tinycast is allowed under \
                    Privacy & Security › Local Network.
                    """)
        case .unreachable(isLocal: false):
            String(localized: "Check the address and your internet connection.")
        case .needsHTTPS:
            String(localized: "Only addresses on your home network can be reached without encryption.")
        case .refusedToken:
            String(localized: "Create a new long-lived access token in Home Assistant, then add it in Settings.")
        case .lost, .declined: nil
        }
    }
}

private extension String {
    var capitalizedFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}
