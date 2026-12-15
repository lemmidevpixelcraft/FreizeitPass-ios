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
