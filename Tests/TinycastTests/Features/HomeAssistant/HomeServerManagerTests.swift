import Foundation
import Testing

@testable import Tinycast

@MainActor
@Suite struct HomeServerManagerTests {
    /// Two homes whose rooms and lamps have the same IDs, as two real ones easily do.
    private final class Homes {
        var servers: [HomeServer] = []
        var made: [String: [ScriptedHome]] = [:]
        var tokens = ["cottage.local": "good", "office.local": "good"]
    }

    private let homes = Homes()
    private let folder = FileManager.default.temporaryDirectory.appending(path: "homes-\(UUID())")
    private let cottage = UUID()
    private let office = UUID()

    init() {
        homes.servers = [server(office, "office.local"), server(cottage, "cottage.local")]
    }

    private func server(_ id: UUID, _ host: String, name: String = "") -> HomeServer {
        HomeServer(
            id: id, name: name, credentials: HomeCredentials(address: HomeAddress(host)!, token: "good"))
    }

    private func outlines() -> HomeOutlineStore {
        HomeOutlineStore(fileURL: folder.appending(path: "home-rooms.json"))
    }

    private func makeManager(linger: Duration = .seconds(60)) -> HomeServerManager {
        HomeServerManager(
            outlines: outlines(), loadServers: { [homes] in homes.servers },
            makeSocket: { [homes] address in
                let host = address.url.host() ?? ""
                let home = ScriptedHome()
                home.state.withLock {
                    $0.name = host == "office.local" ? "Office" : "Cottage"
                    $0.token = homes.tokens[host] ?? ""
                }
                homes.made[host, default: []].append(home)
                return home
            },
            timing: .init(linger: linger, connect: .seconds(60), anticipation: .seconds(60)))
    }

    private func until(_ condition: () -> Bool) async {
        for _ in 0..<12_000 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }

    private func calls(_ host: String) -> Int {
        homes.made[host]?.flatMap(\.sentTypes).count { $0 == "call_service" } ?? 0
    }

    @Test func everyHomeConnectsAndIsListedByName() async {
        let manager = makeManager()
        manager.open()
        await until { [cottage, office].allSatisfy { manager.store($0)?.phase == .ready } }
        manager.reload()
        #expect(manager.servers.map { manager.title($0.id) } == ["Cottage", "Office"])
    }

    @Test func aCommandReachesOnlyItsOwnHome() async throws {
        let manager = makeManager()
        manager.open()
        let store = try await manager.connected(to: office)
        try await store.perform(.turnOn, on: [store.directory.entity(id: "light.lamp")!])
        #expect(calls("office.local") == 1)
        #expect(calls("cottage.local") == 0)
        await until { manager.store(cottage)?.phase == .ready }
        #expect(manager.store(cottage)?.directory.entity(id: "light.lamp")?.state == "off")
    }

    @Test func oneHomeRefusingLeavesTheOtherWorking() async {
        homes.tokens["office.local"] = "changed"
        let manager = makeManager()
        manager.open()
        await until { manager.store(cottage)?.phase == .ready }
        await until { manager.store(office)?.phase == .failed(.refusedToken) }
        await #expect(throws: HomeError.refusedToken) { try await manager.connected(to: office) }
    }

    @Test func aRemovedHomeIsLetGoOf() async {
        let manager = makeManager()
        manager.open()
        await until { manager.store(office)?.phase == .ready }
        homes.servers.removeAll { $0.id == office }
        manager.open()
        #expect(manager.store(office) == nil)
        #expect(homes.made["office.local"]?[0].state.withLock { $0.isClosed } == true)
    }

    /// The launcher's ↵ with no screen up: connect, act, and do not stay.
    @Test func oneCommandConnectsOneHomeForAWhile() async throws {
        let manager = makeManager(linger: .milliseconds(50))
        _ = try await manager.connected(to: cottage)
        #expect(homes.made["office.local"] == nil)
        await until { homes.made["cottage.local"]?[0].state.withLock { $0.isClosed } == true }
        #expect(homes.made["cottage.local"]?.count == 1)
    }

    @Test func roomsAreRememberedForTheNextLaunch() async {
        homes.servers = [server(cottage, "cottage.local", name: "Weekends")]
        await makeManager().learnMissingOutlines()
        let kept = outlines().outlines[cottage]
        #expect(kept?.name == "Weekends")
        #expect(kept?.rooms.map(\.name) == ["Den"])
        #expect(kept?.device(id: "light.lamp")?.device.name == "Lamp")
        let connections = homes.made["cottage.local"]?.count
        await makeManager().learnMissingOutlines()
        #expect(homes.made["cottage.local"]?.count == connections)
    }
}
