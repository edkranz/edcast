import Foundation

public enum CurrencyFeed: String, Codable, CodingKeyRepresentable, Sendable {
    case fiat, crypto

    public static let cryptoCodes = CalcCurrency.crypto.map(\.code)

    static func forCode(_ code: String) -> Self {
        cryptoCodes.contains(code) ? .crypto : .fiat
    }

    public struct Snapshot: Codable, Equatable, Sendable {
        let base: String
        let rates: [String: Double]
        public let fetchedAt: Date

        public var pricesCoins: Bool {
            CurrencyFeed.cryptoCodes.contains { rates[$0] != nil }
        }

        func rate(for code: String) -> Double? {
            if code == base { return 1 }
            guard let rate = rates[code], rate > 0, rate.isFinite else { return nil }
            return rate
        }
    }

    /// The public table names the base in lowercase and quotes every code as units of it.
    private struct Payload: Decodable {
        let usd: [String: Double]
    }

    /// The table mixes in hundreds of minor tokens, so only the codes the app knows get through.
    private static let codes: [Self: Set<String>] = [
        .fiat: Set(CurrencyData.all.map(\.code)).subtracting(["USD"]), .crypto: Set(cryptoCodes)
    ]

    public func snapshot(from data: Data, now: Date) throws -> Snapshot {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        var rates: [String: Double] = [:]
        for (code, rate) in payload.usd where rate > 0 && rate.isFinite {
            let code = code.uppercased()
            if Self.codes[self]?.contains(code) == true { rates[code] = rate }
        }
        guard !rates.isEmpty else { throw URLError(.cannotParseResponse) }
        return Snapshot(base: "USD", rates: rates, fetchedAt: now)
    }
}
