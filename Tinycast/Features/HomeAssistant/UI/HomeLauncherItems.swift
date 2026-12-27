import Foundation

/// Rooms and chosen devices as launcher entries, built from what is known without a connection.
enum HomeLauncherItems {
    private static let url = URL(string: "tinycast://home-assistant")!

    static func entries(
        outlines: [UUID: HomeOutline], title: (UUID) -> String, showsRooms: Bool, chosen: [String]
    ) -> [AppEntry] {
        /// The home is worth naming only when there is another to confuse it with.
        let homes = outlines.count > 1 ? Dictionary(uniqueKeysWithValues: outlines.keys.map { ($0, title($0)) }) : [:]
        let devices = Set(chosen).compactMap(HomeItemID.init(rawValue:)).compactMap { id -> AppEntry? in
            guard let (device, room) = outlines[id.server]?.device(id: id.id) else { return nil }
            return entry(id, device, in: room, home: homes[id.server])
        }
        guard showsRooms else { return sorted(devices) }
        let rooms = outlines.flatMap { server, outline in
            outline.rooms.map { room in
                var entry = AppEntry(
                    id: HomeItemID(server: server, id: room.id).roomEntryID, name: HomeWording.name(room),
                    url: url, bundleID: nil, kind: .homeRoom)
                entry.subtitle = homes[server]
                entry.symbolName = HomeWording.symbol(room.kind)
                return entry
            }
        }
        return sorted(devices) + sorted(rooms)
    }

    /// `kitchen lamp` finds a lamp filed under the kitchen, though neither half says both.
    private static func entry(
        _ id: HomeItemID, _ device: HomeOutline.Device, in room: HomeOutline.Room, home: String?
    ) -> AppEntry {
        var entry = AppEntry(
            id: id.deviceEntryID, name: device.name, url: url, bundleID: nil, kind: .homeDevice)
        entry.subtitle = HomeWording.place(room: room, home: home)
        entry.symbolName = HomeWording.symbol(device.entity)
        if room.kind == .area, !device.name.localizedStandardContains(room.name) {
            entry.addAlternateTitle("\(room.name) \(device.name)")
        }
        return entry
    }

    private static func sorted(_ entries: [AppEntry]) -> [AppEntry] {
        entries.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }
}
