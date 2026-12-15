import Foundation

/// Shared cent-accurate formatting, aggregation and localized amount entry.
enum BonusAmounts {
    static func format(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: amount)) ?? "0,00 €"
    }

    static func total(_ amounts: [Double]) -> Double {
        let result = amounts.reduce(Decimal.zero) { sum, amount in
            guard amount.isFinite, let value = Decimal(string: String(amount), locale: Locale(identifier: "en_US_POSIX")) else { return sum }
            return sum + value
        }
        return NSDecimalNumber(decimal: result).doubleValue
    }

    /// Accepts 12,50 / 12.50 / 1.234,56 / 1,234.56 and optional EUR/€.
    /// Invalid input is rejected instead of silently saving zero.
    static func parse(_ input: String) -> Double? {
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 0 }
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "EUR", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00a0}", with: "")
            .replacingOccurrences(of: "\u{202f}", with: "")
        if text.isEmpty { return nil }
        if let comma = text.lastIndex(of: ","), let dot = text.lastIndex(of: ".") {
            let decimalSeparator: Character = comma > dot ? "," : "."
            let groupingSeparator = decimalSeparator == "," ? "." : ","
            let pattern = decimalSeparator == ","
                ? #"^\d{1,3}(?:\.\d{3})+,\d{1,2}$"#
                : #"^\d{1,3}(?:,\d{3})+\.\d{1,2}$"#
            guard text.range(of: pattern, options: .regularExpression) != nil else { return nil }
            text = text.replacingOccurrences(of: groupingSeparator, with: "")
        }
        text = text.replacingOccurrences(of: ",", with: ".")
        // Do not let Decimal's permissive parser accept a numeric prefix of garbage.
        guard text.range(of: #"^\d+(?:\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        let amount = NSDecimalNumber(decimal: value).doubleValue
        return amount.isFinite && amount >= 0 ? amount : nil
    }
}


var passed = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message); passed += 1
}
check(BonusAmounts.parse("12,50") == 12.5, "German decimal comma")
check(BonusAmounts.parse("12.50") == 12.5, "Decimal dot")
check(BonusAmounts.parse("0,01") == 0.01, "One cent")
check(BonusAmounts.parse("1.234,56") == 1234.56, "German thousands grouping")
check(BonusAmounts.parse("1,234.56") == 1234.56, "English thousands grouping")
check(BonusAmounts.parse(" EUR 12,50 ") == 12.5, "Currency token")
check(BonusAmounts.parse("12,50 €") == 12.5, "Euro suffix")
check(BonusAmounts.parse("1 234,56") == 1234.56, "Spaced grouping")
check(BonusAmounts.parse("1\u{202f}234,56") == nil, "Literal escape rejected")
check(BonusAmounts.parse("1 234,56") == 1234.56, "Narrow nonbreaking space")
check(BonusAmounts.parse("") == 0, "A usage with no amount is allowed")
check(BonusAmounts.parse("0,00") == 0, "Explicit zero")
check(BonusAmounts.parse("EUR") == nil, "Currency token without amount rejected")
check(BonusAmounts.parse("abc") == nil, "Invalid input rejected")
check(BonusAmounts.parse("12,50abc") == nil, "Numeric prefix of invalid input rejected")
check(BonusAmounts.parse("-12,50") == nil, "Negative savings rejected")
check(BonusAmounts.parse("1,2.34") == nil, "Malformed grouping rejected")
check(BonusAmounts.parse("12,500") == nil, "Overprecision rejected, not silently rounded")
check(BonusAmounts.parse("1e3") == nil, "Exponent input rejected")
check(BonusAmounts.parse("nan") == nil, "Nonfinite input rejected")
check(BonusAmounts.total([0.1,0.2]) == 0.3, "Decimal sum avoids binary drift")
check(BonusAmounts.total([12.5,0.35,2.15]) == 15, "Mixed cent amounts")
check(BonusAmounts.total([]) == 0, "Empty season")
let locale = Locale.current
let formatter = NumberFormatter()
formatter.numberStyle = .currency
formatter.currencyCode = "EUR"
formatter.minimumFractionDigits = 2
formatter.maximumFractionDigits = 2
check(BonusAmounts.format(12.5) == formatter.string(from: NSNumber(value: 12.5)), "Currency displays cents")
check(BonusAmounts.format(0) == formatter.string(from: NSNumber(value: 0)), "Zero displays two decimals")
print("Passed \(passed) bonus amount checks.")
