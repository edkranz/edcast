import Foundation

/// What a room or device can be told, for its own screen and for the launcher's ⌘K alike.
@MainActor
enum HomeActionsMenu {
    private static let whites = [2700, 4000, 6000]
    private static let colors = ["red", "orange", "yellow", "green", "blue", "purple", "pink"]

    /// What a room offers beyond being opened.
    static func items(
        room: HomeRoom, server: UUID, coordinator: HomeCoordinator
    ) -> [PopoverMenuItem] {
        var items: [PopoverMenuItem] = []
        let lights = room.lights
        if lights.contains(where: \.isActive) {
            items.append(
                PopoverMenuItem(
                    title: String(localized: "Turn Off All Lights"), systemImage: "lightbulb.slash"
                ) { coordinator.switchLights(in: room, server: server, on: false) })
        }
        if lights.contains(where: { !$0.isActive }) {
            items.append(
                PopoverMenuItem(title: String(localized: "Turn On All Lights"), systemImage: "lightbulb") {
                    coordinator.switchLights(in: room, server: server, on: true)
                })
        }
        return items
    }

    /// `run` is the caller's: a screen stays up where the launcher leaves. Nor has it the arrows.
    static func items(
        entity: HomeEntity, hasArrows: Bool = true, run: @escaping (HomeCommand) -> Void
    ) -> [PopoverMenuItem] {
        func item(
            _ command: HomeCommand, title: String? = nil, startsSection: Bool = false,
            shortcut: String? = nil
        ) -> PopoverMenuItem {
            PopoverMenuItem(
                title: title ?? HomeWording.title(command, entity),
                systemImage: HomeWording.symbol(command), startsSection: startsSection, shortcut: shortcut
            ) { run(command) }
        }
        var items = entity.commands.enumerated().map { index, command in
            item(command, shortcut: index == 0 ? "↵" : nil)
        }
        if let level = HomeLevel(entity) {
            let up = item(
                .level(level.stepped(1)), title: raise(level.kind), startsSection: true,
                shortcut: hasArrows ? "→" : nil)
            let down = item(.level(level.stepped(-1)), title: lower(level.kind),
                shortcut: hasArrows ? "←" : nil)
            items += [up, down]
            if level.isPercentage {
                items += [100, 75, 50, 25].filter(level.range.contains).map { item(.level($0)) }
            }
        }
        for (index, option) in entity.options.enumerated() where option != entity.state {
            items.append(item(.option(option), startsSection: index == 0))
        }
        if entity.isAvailable, entity.takesWhites || entity.takesColors {
            items += whites.enumerated().map { item(.white(kelvin: $1), startsSection: $0 == 0) }
        }
        if entity.isAvailable, entity.takesColors {
            items += colors.enumerated().map { item(.color($1), startsSection: $0 == 0) }
        }
        return items
    }

    private static func raise(_ kind: HomeLevel.Kind) -> String {
        switch kind {
        case .brightness: String(localized: "Brighter")
        case .position: String(localized: "Open Further")
        case .speed: String(localized: "Faster")
        case .volume: String(localized: "Louder")
        case .temperature: String(localized: "Warmer")
        case .humidity, .number: String(localized: "Increase")
        }
    }

    private static func lower(_ kind: HomeLevel.Kind) -> String {
        switch kind {
        case .brightness: String(localized: "Dimmer")
        case .position: String(localized: "Close Further")
        case .speed: String(localized: "Slower")
        case .volume: String(localized: "Quieter")
        case .temperature: String(localized: "Cooler")
        case .humidity, .number: String(localized: "Decrease")
        }
    }
}
