import Foundation

/// Uses store amounts, never parsed display strings or a hardcoded pack recommendation.
nonisolated struct QuestionPackPricing: Equatable, Sendable {
    let pack: QuestionPack
    let amount: Decimal
    let currency: String
    let unitAmount: Decimal

    init?(pack: QuestionPack, amount: Decimal, currency: String?) {
        guard !amount.isNaN, amount > 0, let currency, currency.count == 3,
              currency.allSatisfy({ $0.isASCII && $0.isUppercase }) else { return nil }
        let unit = amount / Decimal(pack.questions)
        guard !unit.isNaN, unit > 0 else { return nil }
        self.pack = pack; self.amount = amount; self.currency = currency; unitAmount = unit
    }

    /// Preserve the StoreKit formatter's locale and currency precision without mutating it.
    /// The UI labels this figure approximate because the formatter may round a fraction.
    func formattedUnitPrice(using storeFormatter: NumberFormatter?) -> String? {
        guard let formatter = storeFormatter?.copy() as? NumberFormatter,
              formatter.currencyCode == currency,
              [.currency, .currencyISOCode, .currencyPlural, .currencyAccounting].contains(formatter.numberStyle),
              let value = formatter.string(from: NSDecimalNumber(decimal: unitAmount)),
              let displayed = formatter.number(from: value), displayed.decimalValue > 0 else { return nil }
        return value
    }

    /// No comparison across currencies, incomplete/duplicate quotes or tied unit prices.
    /// Callers must supply all available packs before describing one as the lowest priced.
    static func lowestUnitPrice(_ quotes: [Self]) -> QuestionPack? {
        guard quotes.count >= 2, Set(quotes.map(\.currency)).count == 1,
              Set(quotes.map(\.pack)).count == quotes.count,
              let lowest = quotes.min(by: { $0.unitAmount < $1.unitAmount }),
              quotes.filter({ $0.unitAmount == lowest.unitAmount }).count == 1 else { return nil }
        return lowest.pack
    }
}
