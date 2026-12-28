import Foundation
import Testing

@testable import Tinycast

@MainActor
@Suite struct HomeLauncherItemsTests {
    private let cottage = UUID()
    private let office = UUID()

    private static func outline(_ name: String) -> HomeOutline {
        HomeOutline(
            name: name,
            rooms: [
                .init(
                    id: "kitchen", kind: .area, name: "Kitchen",
                    devices: [
                        .init(id: "light.ceiling", name: "Ceiling"),
                        .init(id: "light.kitchen_lamp", name: "Kitchen Lamp")
                    ]),
                .init(id: HomeDirectory.routinesID, kind: .routines, name: "", devices: [])
            ])
    }

    private func device(_ id: String, _ server: UUID) -> String {
        HomeItemID(server: server, id: id).rawValue
    }

    private func entries(
        _ outlines: [UUID: HomeOutline], rooms: Bool = true, chosen: [String] = []
    ) -> [AppEntry] {
        HomeLauncherItems.entries(
            outlines: outlines, title: { outlines[$0]?.name ?? "" }, showsRooms: rooms, chosen: chosen)
    }

    @Test func onlyChosenDevicesAreListed() {
        let home = [cottage: Self.outline("Cottage")]
        #expect(entries(home).map(\.kind) == [.homeRoom, .homeRoom])
        let chosen = entries(home, rooms: false, chosen: [device("light.ceiling", cottage)])
        #expect(chosen.map(\.name) == ["Ceiling"])
        #expect(chosen.first?.subtitle == "Kitchen")
        #expect(chosen.first?.alternateTitles == ["Kitchen Ceiling"])
    }

    @Test func aDeviceNamedForItsRoomIsNotNamedTwice() {
        let listed = entries(
            [cottage: Self.outline("Cottage")], rooms: false, chosen: [device("light.kitchen_lamp", cottage)])
        #expect(listed.first?.alternateTitles == [])
    }

    @Test func severalHomesAreToldApart() {
        let homes = [cottage: Self.outline("Cottage"), office: Self.outline("Office")]
        let listed = entries(homes, chosen: [device("light.ceiling", office), device("light.ceiling", cottage)])
        #expect(Set(listed.map(\.id)).count == listed.count)
        #expect(
            Set(listed.filter { $0.kind == .homeDevice }.compactMap(\.subtitle))
                == ["Kitchen · Cottage", "Kitchen · Office"])
    }

    @Test func whatAHomeNoLongerHasIsLeftOut() {
        let gone = [device("light.sold", cottage), device("light.ceiling", office), "nonsense"]
        #expect(entries([cottage: Self.outline("Cottage")], rooms: false, chosen: gone).isEmpty)
    }

    @Test func anEntryIDLeadsBackToItsItem() {
        let item = HomeItemID(server: cottage, id: "light.kitchen/odd")
        #expect(HomeItemID(entryID: item.deviceEntryID) == item)
        #expect(HomeItemID(entryID: item.roomEntryID) == item)
        #expect(HomeItemID(entryID: "command:home-assistant") == nil)
    }

    /// Typing `rooms` is asking for the home's as much as for a window room.
    @Test func roomsAnswerToTheirCategory() {
        #expect(AppEntry.Kind.matching(by: LauncherOrder.CategoryQuery("rooms")).contains(.homeRoom))
    }
}
