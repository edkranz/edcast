import Foundation

/// Decodes the public rate table into one snapshot. Pure, so `CalcTests` covers it.
enum CurrencyFeed {
    /// The feed names the base in lowercase and quotes every code as units of it.
    private struct Payload: Decodable {
        let usd: [String: Double]
    }

    /// The table mixes in hundreds of minor tokens, so only the codes the app knows get through.
    private static let knownCodes = Set(CurrencyData.all.map(\.code)).union(CalcCurrency.cryptoCodes)

    /// One units-per-base table; `complete` is false when it prices no coin.
    static func snapshot(
        _ data: Data, now: Date
    ) throws -> (rates: CurrencyRates, complete: Bool) {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        var rates: [String: Double] = [:]
        for (code, rate) in payload.usd where rate > 0 && rate.isFinite {
            let code = code.uppercased()
            if knownCodes.contains(code) { rates[code] = rate }
        }
        rates["USD"] = 1
        guard rates.count > 1 else { throw URLError(.cannotParseResponse) }
        let snapshot = CurrencyRates(base: "USD", rates: rates, fetchedAt: now)
        return (snapshot, pricesCoins(snapshot))
    }

    /// Only whole snapshots are persisted, so a cached one pricing no coin predates them entirely.
    static func pricesCoins(_ snapshot: CurrencyRates) -> Bool {
        CalcCurrency.cryptoCodes.contains { snapshot.rates[$0] != nil }
    }
}
