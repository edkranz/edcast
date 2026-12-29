import Foundation

/// The report card Settings shows, in whole percent so it changes only when the reader would see it.
struct HabitSummary: Codable, Equatable, Sendable {
    var launches = 0
    /// How often the top two held what was opened; nil until there is enough to say.
    var predictedPercent: Int?
    /// The same for the most-used order, which predictions have to beat.
    var usualPercent: Int?
    var isProven = false
    var usesNetwork = false
    /// Nothing stored, so there is nothing to clear.
    var isEmpty = true
}
