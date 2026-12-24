import Foundation

enum HomeError: Error, Equatable, Sendable {
    case unreachable(isLocal: Bool)
    /// macOS refuses an unencrypted connection to anything but a local address.
    case needsHTTPS
    case refusedToken
    case lost
    /// Home Assistant's own words for why a command failed.
    case declined(String)
}
