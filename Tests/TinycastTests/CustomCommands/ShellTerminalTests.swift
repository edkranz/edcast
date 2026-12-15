import Foundation
import Testing

@testable import Tinycast

struct ShellTerminalTests {
    @Test func aMissingTerminalFallsBackToTheOneMacOSHas() {
        #expect(ShellTerminal.ghostty.resolved { $0 == .ghostty } == .ghostty)
        #expect(ShellTerminal.ghostty.resolved { _ in false } == .terminal)
    }

    @Test(arguments: [ShellTerminal.ghostty, .terminal, .iterm])
    func aCommandCannotEndItsOwnStringLiteral(_ terminal: ShellTerminal) throws {
        let script = try #require(terminal.appleScript(running: #"echo "a\b""#, in: "/Users/me"))
        #expect(script.contains(#""echo \"a\\b\"""#))
    }

    @Test func aBareTerminalOpensWithNothingTyped() throws {
        let script = try #require(ShellTerminal.ghostty.appleScript(running: "", in: "/"))
        #expect(!script.contains("initial input"))
    }

    @Test func onlyTerminalsWithoutAppleEventsUseAScriptFile() {
        #expect(ShellTerminal.warp.appleScript(running: "ls", in: "/") == nil)
        #expect(ShellTerminal.outputWindow.appleScript(running: "ls", in: "/") == nil)
    }

    @Test func aScriptFileQuotesWhatWasTyped() {
        let script = ShellTerminal.script(running: "echo 'hi'", in: "/tmp/a b", shell: "/bin/zsh")
        #expect(script.contains(#"cd -- '/tmp/a b'"#))
        #expect(script.contains(#"-ilc 'echo '\''hi'\'''"#))
        #expect(script.hasSuffix("exec '/bin/zsh' -il"))
    }
}
