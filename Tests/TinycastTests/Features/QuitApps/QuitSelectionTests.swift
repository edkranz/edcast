import Foundation
import Testing

@testable import Tinycast

struct QuitSelectionTests {
    private static let mail = QuittableApp(pid: 30, name: "Mail", url: nil)
    private static let safari = QuittableApp(pid: 20, name: "Safari", url: nil)
    private static let arc = QuittableApp(pid: 40, name: "arc", url: nil)

    private static func listing(_ apps: [QuittableApp]) -> QuitSelection {
        var selection = QuitSelection()
        selection.list(apps)
        return selection
    }

    @Test func appsAreListedByNameWhateverTheirCase() {
        #expect(Self.listing([Self.safari, Self.mail, Self.arc]).apps == [Self.arc, Self.mail, Self.safari])
    }

    @Test func twoCopiesOfOneAppKeepAStableOrderAndTickApart() {
        let second = QuittableApp(pid: 10, name: "Mail", url: nil)
        var selection = Self.listing([Self.mail, second])
        #expect(selection.apps == [second, Self.mail])
        selection.toggle(second)
        #expect(selection.isTicked(second))
        #expect(!selection.isTicked(Self.mail))
    }

    @Test func togglingTwiceUnticks() {
        var selection = Self.listing([Self.mail, Self.safari])
        selection.toggle(Self.mail)
        #expect(selection.ticked == [Self.mail.pid])
        selection.toggle(Self.mail)
        #expect(selection.ticked.isEmpty)
    }

    @Test func aTickGoesWithItsAppAndTheOthersStay() {
        var selection = Self.listing([Self.mail, Self.safari])
        selection.toggle(Self.mail)
        selection.toggle(Self.safari)
        selection.list([Self.safari, Self.arc])
        #expect(selection.ticked == [Self.safari.pid])
    }

    @Test func anAppThatIsNotListedCannotBeTicked() {
        var selection = Self.listing([Self.mail])
        selection.toggle(Self.safari)
        #expect(selection.ticked.isEmpty)
    }

    @Test func filteringNarrowsTheRowsAndKeepsTheTicks() {
        var selection = Self.listing([Self.mail, Self.safari, Self.arc])
        selection.toggle(Self.mail)
        #expect(selection.matching(" saf ") == [Self.safari])
        #expect(selection.matching("zzz").isEmpty)
        #expect(selection.matching("  ").count == 3)
        #expect(selection.ticked == [Self.mail.pid])
    }
}
