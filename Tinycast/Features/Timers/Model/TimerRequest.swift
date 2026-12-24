import Foundation

/// What a typed phrase asks for, before anything has started.
enum TimerRequest: Equatable, Sendable {
    case timer(seconds: TimeInterval, label: String?)
    case stopwatch(label: String?)
    case alarm(at: Date, label: String?)

    var label: String? {
        switch self {
        case .timer(_, let label), .stopwatch(let label), .alarm(_, let label): label
        }
    }
}
