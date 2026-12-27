import SwiftUI

/// Which rooms and devices the launcher finds without opening Home Assistant first.
struct HomeLauncherSection: View {
    @Environment(HomeOutlineStore.self) private var outlines
    @Environment(AppSettings.self) private var settings
    @Environment(VisibilityStore.self) private var visibility

    @State private var query = ""
    @State private var expanded: Set<HomeItemID> = []

    /// One flat list with whole IDs: two homes may both have a room or device called the same.
    private enum Row: Identifiable {
        case home(UUID, name: String)
        case room(HomeOutline.Room, HomeItemID)
        case wholeRoom(HomeOutline.Room, HomeItemID)
        case device(HomeOutline.Device, HomeItemID, place: String?)

        var id: String {
            switch self {
            case .home(let id, _): id.uuidString
            case .room(_, let id): id.roomEntryID
            case .wholeRoom(_, let id): "all-\(id.roomEntryID)"
            case .device(_, let id, _): id.deviceEntryID
            }
        }
    }

    private var rows: [Row] {
        let homes = outlines.outlines.sorted {
            $0.value.name.localizedStandardCompare($1.value.name) == .orderedAscending
        }
        let words = query.split(whereSeparator: \.isWhitespace)
        return homes.flatMap { server, outline in
            let rows =
                words.isEmpty
                ? outline.rooms.flatMap { roomRows($0, server: server) }
                : matches(words, in: outline, server: server)
            guard homes.count > 1, !rows.isEmpty else { return rows }
            return [.home(server, name: outline.name)] + rows
        }
    }

    private func roomRows(_ room: HomeOutline.Room, server: UUID) -> [Row] {
        let id = HomeItemID(server: server, id: room.id)
        guard expanded.contains(id) else { return [.room(room, id)] }
        let devices = room.devices.map {
            Row.device($0, HomeItemID(server: server, id: $0.id), place: nil)
        }
        return [.room(room, id), .wholeRoom(room, id)] + devices
    }

    private func matches(_ words: [Substring], in outline: HomeOutline, server: UUID) -> [Row] {
        outline.rooms.flatMap { room in
            let place = HomeWording.name(room)
            return room.devices.filter { device in
                words.allSatisfy("\(place) \(device.name)".localizedStandardContains)
            }
            .map { Row.device($0, HomeItemID(server: server, id: $0.id), place: place) }
        }
    }

    var body: some View {
        @Bindable var settings = settings
        return Section {
            Toggle(isOn: $settings.homeRoomsShowInLauncher) {
                SettingsRowTitle(.homeAssistantLauncher, "Show rooms in launcher")
            }
            if outlines.outlines.isEmpty {
                Text("Add a home to choose which of its devices the launcher finds.")
                    .foregroundStyle(.secondary)
            } else {
                SettingsRowTitle(.homeAssistantLauncher, "Devices in Launcher")
                SettingsFilterField(prompt: "Search devices…", query: $query)
            }
            ForEach(rows) { row in
                switch row {
                case .home(_, let name): Text(name).font(.headline)
                case .room(let room, let id): roomRow(room, id)
                case .wholeRoom(let room, let id): wholeRoomRow(room, id)
                case .device(let device, let id, let place): deviceRow(device, id, place: place)
                }
            }
        } header: {
            SettingsSectionHeader(.homeAssistantLauncher)
        } footer: {
            Text("A chosen device answers to its name in the launcher, and ↵ switches it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Rows

    private func chosen(in room: HomeOutline.Room, _ id: HomeItemID) -> Int {
        room.devices.count {
            settings.homeLauncherDevices.contains(HomeItemID(server: id.server, id: $0.id).rawValue)
        }
    }

    private func roomRow(_ room: HomeOutline.Room, _ id: HomeItemID) -> some View {
        let isExpanded = expanded.contains(id)
        return SettingsRow(
            title: HomeWording.name(room),
            subtitle: String(localized: "\(chosen(in: room, id)) of \(room.devices.count) shown")
        ) {
            SettingsSymbolTile(symbol: HomeWording.symbol(room.kind), tint: SettingsTab.homeAssistant.tint)
        } trailing: {
            Toggle(
                "Show \(HomeWording.name(room)) in launcher",
                isOn: Binding(
                    get: { visibility.isItemVisible(key: id.roomEntryID) },
                    set: { visibility.setItemVisible($0, forKey: id.roomEntryID) })
            )
            .toggleStyle(.checkbox)
            .labelsHidden()
            .settingsEnabled(settings.homeRoomsShowInLauncher)
            Image(systemName: "chevron.down")
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .contentShape(.rect)
        .onTapGesture { expanded.formSymmetricDifference([id]) }
        .accessibilityAddTraits(.isButton)
    }

    private func wholeRoomRow(_ room: HomeOutline.Room, _ id: HomeItemID) -> some View {
        Toggle(
            "All devices in this room",
            isOn: Binding(
                get: { chosen(in: room, id) == room.devices.count },
                set: { shown in
                    for device in room.devices {
                        settings.setHomeDevice(HomeItemID(server: id.server, id: device.id), inLauncher: shown)
                    }
                }))
    }

    private func deviceRow(
        _ device: HomeOutline.Device, _ id: HomeItemID, place: String?
    ) -> some View {
        let isShown = settings.homeLauncherDevices.contains(id.rawValue)
        return SettingsRow(title: device.name, subtitle: place) {
            SettingsSymbolTile(symbol: HomeWording.symbol(device.entity), tint: .gray)
        } trailing: {
            if isShown { AliasField(key: id.deviceEntryID, name: device.name) }
            Toggle(
                "Show \(device.name) in launcher",
                isOn: Binding(get: { isShown }, set: { settings.setHomeDevice(id, inLauncher: $0) })
            )
            .toggleStyle(.checkbox)
            .labelsHidden()
        }
    }
}

extension AppSettings {
    func setHomeDevice(_ device: HomeItemID, inLauncher shown: Bool) {
        guard homeLauncherDevices.contains(device.rawValue) != shown else { return }
        if shown {
            homeLauncherDevices.append(device.rawValue)
        } else {
            homeLauncherDevices.removeAll { $0 == device.rawValue }
        }
    }
}
