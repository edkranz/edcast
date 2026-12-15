import Foundation

/// Where a `>` command runs: a terminal that stays open for the next one, or the output window.
enum ShellTerminal: String, CaseIterable, Identifiable, Sendable {
    case ghostty
    case terminal
    case iterm
    case warp
    case outputWindow

    var id: String { rawValue }

    /// Product names, so only the app's own window is translated.
    var title: String {
        switch self {
        case .ghostty: "Ghostty"
        case .terminal: "Terminal"
        case .iterm: "iTerm"
        case .warp: "Warp"
        case .outputWindow: String(localized: "Output Window")
        }
    }

    /// Nil for the app's own window, which is always there.
    var bundleID: String? {
        switch self {
        case .ghostty: "com.mitchellh.ghostty"
        case .terminal: "com.apple.Terminal"
        case .iterm: "com.googlecode.iterm2"
        case .warp: "dev.warp.Warp-Stable"
        case .outputWindow: nil
        }
    }

    /// Terminal ships with macOS, so a missing choice always has somewhere to land.
    func resolved(isInstalled: (ShellTerminal) -> Bool) -> ShellTerminal {
        isInstalled(self) ? self : .terminal
    }

    /// Nil where the terminal takes no Apple events and opens a script file instead.
    func appleScript(running command: String, in directory: String) -> String? {
        let line = Self.literal(command)
        switch self {
        // Activating last: a cold terminal told to activate first also opens an empty window.
        case .ghostty:
            return """
                tell application id "com.mitchellh.ghostty"
                    set shellSettings to new surface configuration
                    set initial working directory of shellSettings to \(Self.literal(directory))
                    \(command.isEmpty ? "" : "set initial input of shellSettings to \(line) & linefeed")
                    new window with configuration shellSettings
                    activate
                end tell
                """
        case .terminal:
            return """
                tell application id "com.apple.Terminal"
                    do script \(line)
                    activate
                end tell
                """
        case .iterm:
            return """
                tell application id "com.googlecode.iterm2"
                    set shellWindow to (create window with default profile)
                    tell current session of shellWindow to write text \(line)
                    activate
                end tell
                """
        case .warp, .outputWindow:
            return nil
        }
    }

    /// Deletes itself, runs the line as typed, then stays as a shell for whatever comes next.
    static func script(running command: String, in directory: String, shell: String) -> String {
        """
        #!/bin/zsh
        rm -f -- "$0"
        cd -- \(quoted(directory))
        \(quoted(shell)) -ilc \(quoted(command))
        exec \(quoted(shell)) -il
        """
    }

    private static func literal(_ text: String) -> String {
        let escaped = text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func quoted(_ text: String) -> String {
        "'\(text.replacing("'", with: #"'\''"#))'"
    }
}
