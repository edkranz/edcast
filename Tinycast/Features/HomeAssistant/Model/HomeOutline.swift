import Foundation

/// What a home has, without its state: enough to find a room or device before connecting.
struct HomeOutline: Codable, Equatable, Sendable {
    struct Device: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let name: String
        var deviceClass: String?

        /// Stands in for the live one until the home answers.
        var entity: HomeEntity {
            HomeEntity(
                id: id, state: "unknown", attributes: deviceClass.map { ["device_class": .string($0)] } ?? [:],
                registryName: name)
        }
    }

    struct Room: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let kind: HomeRoom.Kind
        let name: String
        let devices: [Device]
    }

    /// What the home is shown as, the user's own name first.
    let name: String
    let rooms: [Room]

    func room(id: String) -> Room? { rooms.first { $0.id == id } }

    func device(id: String) -> (device: Device, room: Room)? {
        for room in rooms {
            if let device = room.devices.first(where: { $0.id == id }) { return (device, room) }
        }
        return nil
    }
}

extension HomeDirectory {
    func outline(named given: String = "") -> HomeOutline {
        HomeOutline(
            name: given.isEmpty ? name : given,
            rooms: rooms.map { room in
                HomeOutline.Room(
                    id: room.id, kind: room.kind, name: room.name,
                    devices: room.entities.map {
                        HomeOutline.Device(id: $0.id, name: $0.name, deviceClass: $0.deviceClass)
                    })
            })
    }
}
