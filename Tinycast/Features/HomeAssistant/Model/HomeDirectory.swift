import Foundation

struct HomeRoom: Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Equatable, Sendable {
        case area
        /// Scenes, scripts and automations, which belong to the home more than to a room.
        case routines
        case unassigned
    }

    let id: String
    let kind: Kind
    /// Empty outside `.area`, whose names are the user's own.
    let name: String
    let entities: [HomeEntity]
    var temperatureID: String?

    var lights: [HomeEntity] { entities.filter { $0.kind == .light && $0.isAvailable } }
    var temperature: HomeEntity? { entities.first { $0.id == temperatureID } }
}

/// Rooms and what is in them, built from Home Assistant's registries and kept current by its events.
struct HomeDirectory: Equatable, Sendable {
    struct Area: Equatable, Sendable {
        let id: String
        let name: String
        var temperatureID: String?
    }

    /// What the registry says about an entity that its state does not.
    struct Listing: Equatable, Sendable {
        var name: String?
        var areaID: String?
        var isHidden = false
    }

    static let routinesID = "tinycast.routines"
    static let unassignedID = "tinycast.unassigned"

    /// What Home Assistant calls the home.
    private(set) var name = ""
    private var areas: [Area] = []
    private var listings: [String: Listing] = [:]
    private var entities: [String: HomeEntity] = [:]
    private(set) var rooms: [HomeRoom] = []

    init() {}

    init(areas: [Area], listings: [String: Listing], entities: [HomeEntity]) {
        self.areas = areas
        self.listings = listings
        for entity in entities { insert(entity) }
        regroup()
    }

    /// The wire's own shapes: `list_for_display` abbreviates its keys to save bytes.
    init(
        areas: JSONValue, devices: JSONValue, registry: JSONValue, states: JSONValue,
        config: JSONValue = .null
    ) {
        let areas = (areas.arrayValue ?? []).compactMap { value -> Area? in
            guard let area = value.objectValue, let id = area["area_id"]?.stringValue,
                let name = area["name"]?.stringValue
            else { return nil }
            return Area(id: id, name: name, temperatureID: area["temperature_entity_id"]?.stringValue)
        }
        var deviceAreas: [String: String] = [:]
        for case .object(let device) in devices.arrayValue ?? [] {
            if let id = device["id"]?.stringValue { deviceAreas[id] = device["area_id"]?.stringValue }
        }
        var listings: [String: Listing] = [:]
        for case .object(let entry) in registry.objectValue?["entities"]?.arrayValue ?? [] {
            guard let id = entry["ei"]?.stringValue else { continue }
            listings[id] = Listing(
                name: entry["en"]?.stringValue,
                areaID: entry["ai"]?.stringValue ?? entry["di"]?.stringValue.flatMap { deviceAreas[$0] },
                isHidden: entry["hb"]?.boolValue == true || entry["ec"]?.intValue != nil)
        }
        let entities = (states.arrayValue ?? []).compactMap(HomeEntity.init(state:))
        self.init(areas: areas, listings: listings, entities: entities)
        name = config.objectValue?["location_name"]?.stringValue ?? ""
    }

    func room(id: String) -> HomeRoom? { rooms.first { $0.id == id } }

    func entity(id: String) -> HomeEntity? { entities[id] }

    func entities(ids: [String]) -> [HomeEntity] { ids.compactMap { entities[$0] } }

    mutating func apply(_ change: HomeStateChange) {
        switch change {
        case .updated(let entity): insert(entity)
        case .removed(let id): entities[id] = nil
        }
        regroup()
    }

    mutating func replace(_ changed: [HomeEntity]) {
        for entity in changed { entities[entity.id] = entity }
        regroup()
    }

    private mutating func insert(_ entity: HomeEntity) {
        let listing = listings[entity.id]
        guard listing?.isHidden != true, entity.kind != .other else { return }
        var entity = entity
        entity.areaID = listing?.areaID
        entity.registryName = listing?.name
        entities[entity.id] = entity
    }

    private mutating func regroup() {
        let known = Set(areas.map(\.id))
        var byArea: [String: [HomeEntity]] = [:]
        for entity in entities.values {
            if let area = entity.areaID, known.contains(area) {
                byArea[area, default: []].append(entity)
            } else if entity.kind.isRoutine {
                byArea[Self.routinesID, default: []].append(entity)
            } else if !entity.kind.isReadOnly {
                byArea[Self.unassignedID, default: []].append(entity)
            }
        }
        func room(_ id: String, _ kind: HomeRoom.Kind, _ name: String, _ temperatureID: String?)
            -> HomeRoom?
        {
            guard let members = byArea[id] else { return nil }
            return HomeRoom(
                id: id, kind: kind, name: name, entities: members.sorted(by: Self.precedes),
                temperatureID: temperatureID)
        }
        rooms =
            areas.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .compactMap { room($0.id, .area, $0.name, $0.temperatureID) }
            + [room(Self.routinesID, .routines, "", nil), room(Self.unassignedID, .unassigned, "", nil)]
            .compactMap(\.self)
    }

    private static func precedes(_ left: HomeEntity, _ right: HomeEntity) -> Bool {
        if left.kind.rank != right.kind.rank { return left.kind.rank < right.kind.rank }
        let order = left.name.localizedStandardCompare(right.name)
        return order == .orderedSame ? left.id < right.id : order == .orderedAscending
    }

    // MARK: - Search

    struct Match: Equatable, Sendable {
        let entity: HomeEntity
        let room: HomeRoom
    }

    /// Every word must appear in the room or the name, so `kit light` finds the kitchen's lights.
    static func matches(_ query: String, in rooms: [HomeRoom]) -> [Match] {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return rooms.flatMap { room in
            room.entities.compactMap { entity in
                let text = room.name + " " + entity.name
                return words.allSatisfy(text.localizedStandardContains)
                    ? Match(entity: entity, room: room) : nil
            }
        }
    }
}
