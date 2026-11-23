import Foundation

@main enum QuestionPackPricingChecks {
    static func quote(_ pack: QuestionPack, _ amount: String, _ currency: String = "USD") -> QuestionPackPricing {
        QuestionPackPricing(pack: pack, amount: Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX"))!, currency: currency)!
    }
    static func main() {
        let starter = quote(.starter, "1.99"), seeker = quote(.seeker, "4.99")
        let devoted = quote(.devoted, "6.99"), luminary = quote(.luminary, "14.99")
        precondition(QuestionPackPricing.lowestUnitPrice([starter, seeker, devoted, luminary]) == .devoted,
                     "Largest pack must not automatically win")
        precondition(QuestionPackPricing.lowestUnitPrice([starter]) == nil)
        precondition(QuestionPackPricing.lowestUnitPrice([starter, starter, seeker]) == nil)
        precondition(QuestionPackPricing.lowestUnitPrice([starter, quote(.seeker, "1", "INR")]) == nil)
        precondition(QuestionPackPricing.lowestUnitPrice([quote(.starter, "1"), quote(.seeker, "3")]) == nil,
                     "Tied packs must not get a fabricated winner")
        precondition(QuestionPackPricing.lowestUnitPrice([quote(.starter, "4.000000000000000001"), quote(.seeker, "12")]) == .seeker,
                     "Binary floating-point conversion must not erase a real price difference")
        for amount in [Decimal.nan, Decimal(-1), Decimal(0)] {
            precondition(QuestionPackPricing(pack: .starter, amount: amount, currency: "USD") == nil)
        }
        for currency in [nil, "", "usd", "US", "USD ", "US$"] as [String?] {
            precondition(QuestionPackPricing(pack: .starter, amount: 1, currency: currency) == nil)
        }
        // Real Foundation formatters, including zero- and three-decimal currencies and RTL.
        for (locale, currency, price) in [("en_US", "USD", "1.99"), ("de_DE", "EUR", "1.99"),
                                           ("hi_IN", "INR", "199"), ("ja_JP", "JPY", "119"),
                                           ("ar_KW", "KWD", "1.999")] {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: locale); formatter.numberStyle = .currency; formatter.currencyCode = currency
            let pack = quote(.starter, price, currency)
            let expected = formatter.string(from: NSDecimalNumber(decimal: pack.unitAmount))!
            let originalCurrency = formatter.currencyCode, originalDigits = formatter.maximumFractionDigits
            precondition(pack.formattedUnitPrice(using: formatter) == expected)
            precondition(formatter.currencyCode == originalCurrency && formatter.maximumFractionDigits == originalDigits,
                         "Store formatter was mutated")
            let displayed = formatter.number(from: expected)!.decimalValue
            precondition(displayed > 0)
        }
        let yen = NumberFormatter(); yen.locale = Locale(identifier: "ja_JP"); yen.numberStyle = .currency; yen.currencyCode = "JPY"
        precondition(quote(.luminary, "1", "JPY").formattedUnitPrice(using: yen) == nil,
                     "Rounded zero must not imply free questions")
        precondition(starter.formattedUnitPrice(using: yen) == nil, "Wrong-currency formatter accepted")
        let plain = NumberFormatter(); plain.numberStyle = .decimal; plain.currencyCode = "USD"
        precondition(starter.formattedUnitPrice(using: plain) == nil, "A bare number must not stand in for a currency price")
        precondition(starter.formattedUnitPrice(using: nil) == nil)
        print("Question pack pricing checks passed: store decimals, currency comparison, ties, regional formatting and formatter isolation")
    }
}
