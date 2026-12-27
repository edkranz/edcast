import Foundation

/// One thing Home Assistant reports on, as the screen lists it.
struct HomeEntity: Identifiable, Equatable, Sendable {
    /// `light.kitchen`; the part before the dot decides what it can do.
    let id: String
    var state: String
    var attributes: [String: JSONValue]
    /// The name given in the registry, for the rare state that carries none.
    var registryName: String?
    var areaID: String?

    init(
        id: String, state: String, attributes: [String: JSONValue] = [:], registryName: String? = nil,
        areaID: String? = nil
    ) {
        self.id = id
        self.state = state
        self.attributes = attributes
        self.registryName = registryName
        self.areaID = areaID
    }

    var domain: String { String(id.prefix { $0 != "." }) }

    var name: String {
        if let name = attributes["friendly_name"]?.stringValue, !name.isEmpty { return name }
        if let registryName, !registryName.isEmpty { return registryName }
        return id.drop { $0 != "." }.dropFirst().replacingOccurrences(of: "_", with: " ").capitalized
    }

    var deviceClass: String? { attributes["device_class"]?.stringValue }
    var unit: String? { attributes["unit_of_measurement"]?.stringValue }
    var isAvailable: Bool { state != "unavailable" }

    var kind: Kind { Kind(rawValue: domain) ?? .other }

    /// Whether it reads as switched on, which is what lights its icon.
    var isActive: Bool {
        switch kind {
        case .light, .toggle, .fan, .humidifier, .siren, .inputBoolean, .automation, .script,
            .binarySensor:
            state == "on"
        case .cover, .valve: ["open", "opening", "closing"].contains(state)
        case .lock: isAvailable && state != "locked" && state != "unknown"
        case .climate, .waterHeater: isAvailable && state != "off" && state != "unknown"
        case .mediaPlayer: state == "playing"
        case .vacuum: state == "cleaning" || state == "returning"
        case .lawnMower: state == "mowing" || state == "returning"
        case .sensor, .scene, .button, .inputButton, .select, .inputSelect, .number, .inputNumber, .other:
            false
        }
    }

    enum Kind: String, CaseIterable, Sendable {
        case light
        case toggle = "switch"
        case fan
        case cover
        case climate
        case mediaPlayer = "media_player"
        case lock
        case vacuum
        case lawnMower = "lawn_mower"
        case humidifier
        case waterHeater = "water_heater"
        case valve
        case siren
        case inputBoolean = "input_boolean"
        case scene
        case script
        case automation
        case button
        case inputButton = "input_button"
        case select
        case inputSelect = "input_select"
        case number
        case inputNumber = "input_number"
        case binarySensor = "binary_sensor"
        case sensor
        case other

        /// Declaration order is list order, so what is switched most sits on top.
        var rank: Int { Self.allCases.firstIndex(of: self)! }

        var isReadOnly: Bool { self == .sensor || self == .binarySensor || self == .other }

        /// Nothing for ↵ to do on its own, so the launcher opens the room it is in.
        var opensRoom: Bool {
            isReadOnly || [.select, .inputSelect, .number, .inputNumber].contains(self)
        }

        /// What nobody files under a room, and so gets a group of its own.
        var isRoutine: Bool { self == .scene || self == .script || self == .automation }
    }
}
