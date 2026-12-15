// Stand 09.10.2026: identical production Foundation helpers.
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

import Foundation

/// The stored visit total includes admission and parking exactly once.
enum VisitSavings {
    /// Apply the same spelling rules to stored visit keys and profile input.
    /// Existing profiles do not need to be rewritten for their savings to work.
    static func normalizedProfileName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    }

    static func normalizedProfileNames(_ names: [String]) -> [String] {
        Array(Set(names.map { normalizedProfileName($0) }.filter { !$0.isEmpty })).sorted()
    }

    static func decodeAdmissionShares(_ text: String) -> [String: Double] {
        var result: [String: Double] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = normalizedProfileName(String(parts[0]))
            guard !name.isEmpty,
                  let value = Double(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)),
                  value.isFinite, value >= 0 else { continue }
            result[name, default: 0] += value
        }
        return result
    }

    private static func normalizedAmounts(_ amounts: [String: Double]) -> [String: Double] {
        var result: [String: Double] = [:]
        for key in amounts.keys.sorted() {
            let name = normalizedProfileName(key)
            guard !name.isEmpty, let value = amounts[key], value.isFinite, value >= 0 else { continue }
            result[name, default: 0] += value
        }
        return result
    }

    /// Move an existing participant and its exact amount when a profile is renamed.
    /// This does not change a visit's total or parking amount.
    static func renamedProfileAssignment(names: [String], amounts: [String: Double],
                                         from oldName: String, to newName: String)
        -> (names: [String], amounts: [String: Double]) {
        let oldName = normalizedProfileName(oldName)
        let newName = normalizedProfileName(newName)
        let names = normalizedProfileNames(names)
        var amounts = normalizedAmounts(amounts)
        guard !oldName.isEmpty, !newName.isEmpty, oldName != newName else { return (names, amounts) }
        if let value = amounts.removeValue(forKey: oldName) {
            amounts[newName] = BonusAmounts.total([amounts[newName] ?? 0, value])
        }
        return (normalizedProfileNames(names.map { $0 == oldName ? newName : $0 }), amounts)
    }

    static func parking(total: Double, parking: Double) -> Double {
        guard total.isFinite, parking.isFinite else { return 0 }
        return min(max(0, total), max(0, parking))
    }

    static func admission(total: Double, parking: Double) -> Double {
        guard total.isFinite else { return 0 }
        return max(0, BonusAmounts.total([total, -self.parking(total: total, parking: parking)]))
    }

    static func profileAmount(name: String, names: [String], admissionShares: [String: Double],
                              total: Double, parking: Double) -> Double {
        let name = normalizedProfileName(name)
        let names = normalizedProfileNames(names)
        guard names.contains(name) else { return 0 }
        let admission = resolvedAdmissionShares(total: total, parking: parking, names: names, stored: admissionShares)
        let parkingShare = shares(amount: self.parking(total: total, parking: parking), names: names)[name] ?? 0
        return BonusAmounts.total([admission[name] ?? 0, parkingShare])
    }

    /// Old visits without individual amounts keep their original total. Partial
    /// legacy maps allocate only the remainder, rather than counting it twice.
    static func resolvedAdmissionShares(total: Double, parking: Double, names: [String],
                                        stored: [String: Double]) -> [String: Double] {
        let names = normalizedProfileNames(names)
        let stored = normalizedAmounts(stored)
        let amount = admission(total: total, parking: parking)
        var known: [String: Double] = [:]
        for name in names {
            if let value = stored[name], value.isFinite, value >= 0,
               value < Double(Int.max / 100) {
                known[name] = (value * 100).rounded() / 100
            }
        }
        let missing = names.filter { known[$0] == nil }
        let knownTotal = BonusAmounts.total(Array(known.values))
        if !missing.isEmpty, knownTotal <= amount {
            let remainder = max(0, BonusAmounts.total([amount, -knownTotal]))
            return known.merging(shares(amount: remainder, names: missing)) { first, _ in first }
        }
        return shares(amount: amount, names: names, weights: known)
    }

    static func encodeAdmissionShares(_ amounts: [String: Double]) -> String {
        let amounts = normalizedAmounts(amounts)
        return amounts.keys.sorted().map { "\($0)=\(amounts[$0] ?? 0)" }.joined(separator: "\n")
    }

    /// Allocate complete cents, using previous admission amounts as weights.
    /// A vehicle's parking saving is shared rather than multiplied per person.
    static func shares(amount: Double, names: [String], weights: [String: Double] = [:]) -> [String: Double] {
        let names = normalizedProfileNames(names)
        let weights = normalizedAmounts(weights)
        guard !names.isEmpty, amount.isFinite, amount >= 0,
              amount < Double(Int.max / 100) else { return [:] }
        let cents = Int((amount * 100).rounded())
        let rawWeights = names.map { name -> Double in
            let value = weights[name] ?? 0
            return value.isFinite && value > 0 ? value : 0
        }
        let weightSum = rawWeights.reduce(0, +)
        let ratios = weightSum.isFinite && weightSum > 0
            ? rawWeights.map { $0 / weightSum }
            : Array(repeating: 1 / Double(names.count), count: names.count)
        let exact = ratios.map { Double(cents) * $0 }
        var allocated = exact.map { Int($0.rounded(.down)) }
        let remainder = max(0, cents - allocated.reduce(0, +))
        let order = names.indices.sorted {
            let a = exact[$0] - Double(allocated[$0])
            let b = exact[$1] - Double(allocated[$1])
            return a == b ? names[$0] < names[$1] : a > b
        }
        for i in 0..<remainder { allocated[order[i % order.count]] += 1 }
        return Dictionary(uniqueKeysWithValues: names.indices.map { (names[$0], Double(allocated[$0]) / 100) })
    }
}

struct MountainParkingRule {
    let groupID: String
    let hintKey: String
    let sourceURL: String?
    var suggestedAmount: Double? = nil
}

enum MountainParking {
    static func rule(name: String, seedKey: String = "") -> MountainParkingRule? {
        let name = (seedKey.isEmpty ? name : seedKey).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_AT"))
        // These generally free outdoor car parks do not create a ticket saving.
        if name.contains("schlick") || name.contains("rangger") { return nil }
        if name.contains("patscherkofel") {
            return MountainParkingRule(groupID: "patscherkofel", hintKey: "parking_patscherkofel", sourceURL: "https://www.patscherkofelbahn.at/anreise/")
        }
        if name.contains("axamer lizum") {
            return MountainParkingRule(groupID: "axamer-lizum", hintKey: "parking_axamer", sourceURL: "https://www.axamer-lizum.at/anreise")
        }
        if name.contains("glungezer") {
            return MountainParkingRule(groupID: "glungezer", hintKey: "parking_glungezer", sourceURL: "https://www.glungezerbahn.at/service-impressionen/anreise-parkplaetze/", suggestedAmount: 6)
        }
        if name.contains("nordkette") || name.contains("hungerburgbahn") || name.contains("seegrubenbahn") || name.contains("hafelekarbahn") {
            return MountainParkingRule(groupID: "nordkette", hintKey: "parking_nordkette", sourceURL: "https://nordkette.com/service/anfahrt/")
        }
        if name.contains("serles") {
            return MountainParkingRule(groupID: "serles", hintKey: "parking_serles", sourceURL: "https://www.stubai.at/skigebiete/serlesbahnen/info-service/")
        }
        return MountainParkingRule(groupID: name, hintKey: "parking_manual", sourceURL: nil)
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return calendar
    }
}

var checks = 0
func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    checks += 1
    precondition(condition(), label)
}
func same(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.00000001 }
check(same(VisitSavings.admission(total: 46, parking: 6), 40), "Eintritt getrennt")
check(same(VisitSavings.admission(total: 46.35, parking: 6.35), 40), "Centbetrag getrennt")
check(same(VisitSavings.admission(total: 40, parking: 0), 40), "Alter Besuch bleibt gleich")
check(same(VisitSavings.parking(total: 6, parking: 6), 6), "Nur Parkersparnis")
check(same(VisitSavings.parking(total: 6, parking: 9), 6), "Import darf Gesamtbetrag nicht übersteigen")
check(same(VisitSavings.parking(total: 6, parking: -9), 0), "Negative Parkersparnis")
check(same(VisitSavings.parking(total: .infinity, parking: 6), 0), "Unendlicher Gesamtbetrag")
check(same(VisitSavings.parking(total: 6, parking: .nan), 0), "Ungültiger Parkbetrag")
let names = ["Anna", "Ben", "Clara", "David"]
let parking = VisitSavings.shares(amount: 6, names: names)
check(parking.count == 4, "Vier Profile")
check(same(parking["Anna"] ?? -1, 1.5), "Parken wird geteilt")
check(same(BonusAmounts.total(Array(parking.values)), 6), "Nicht viermal sechs Euro")
let small = VisitSavings.shares(amount: 0.01, names: names)
check(same(BonusAmounts.total(Array(small.values)), 0.01), "Centverteilung ohne Verlust")
check(same(small["Anna"] ?? -1, 0.01), "Stabile Restcent-Zuordnung")
check(VisitSavings.shares(amount: 10, names: []).isEmpty, "Keine Profile")
check(VisitSavings.shares(amount: -1, names: names).isEmpty, "Negativer Gesamtbetrag")
check(VisitSavings.shares(amount: .infinity, names: names).isEmpty, "Nicht endlicher Betrag")
check(VisitSavings.shares(amount: 6, names: ["Anna", "Anna", "Ben"]).count == 2, "Profile dedupliziert")
let weighted = VisitSavings.shares(amount: 60, names: ["Anna", "Ben"], weights: ["Anna": 40, "Ben": 20])
check(same(weighted["Anna"] ?? -1, 40), "Tarifrelation bleibt")
check(same(weighted["Ben"] ?? -1, 20), "Kindertarif bleibt")
let totals = names.map { VisitSavings.profileAmount(name: $0, names: names, admissionShares: Dictionary(uniqueKeysWithValues: names.map { ($0, 10.0) }), total: 46, parking: 6) }
check(same(BonusAmounts.total(totals), 46), "Profilgesamtwerte gleich Besuchsgesamtwert")
check(same(totals[0], 11.5), "Eintritt plus Parkanteil")
check(same(VisitSavings.profileAmount(name: "Anna", names: ["Anna", "Ben"], admissionShares: [:], total: 46, parking: 6), 23), "Älteres Backup ohne Profilbeträge")
check(same(VisitSavings.profileAmount(name: "Anna", names: ["Anna", "Ben"], admissionShares: ["Anna": 40, "Ben": 20], total: 60, parking: 0), 40), "Bestehende Pro-Person-Ersparnis bleibt")
check(same(VisitSavings.profileAmount(name: "Fehlt", names: names, admissionShares: [:], total: 46, parking: 6), 0), "Abwesendes Profil")
check(MountainParking.rule(name: "Patscherkofelbahn Igls")?.groupID == "patscherkofel", "Patscherkofel erkannt")
check(MountainParking.rule(name: "Axamer Lizum")?.groupID == "axamer-lizum", "Axamer Lizum erkannt")
check(MountainParking.rule(name: "Glungezerbahn Tulfes")?.suggestedAmount == 6, "Glungezer-Tagesvorschlag")
check(MountainParking.rule(name: "Serlesbahnen Mieders")?.suggestedAmount == nil, "Serles ohne erfundene Ersparnis")
check(MountainParking.rule(name: "Schlick 2000 Fulpmes") == nil, "Schlick ausgeschlossen")
check(MountainParking.rule(name: "Rangger Köpfl Oberperfuss") == nil, "Rangger ausgeschlossen")
check(MountainParking.rule(name: "Hungerburgbahn (Nordkette)")?.groupID == MountainParking.rule(name: "Hafelekarbahn (Nordkette)")?.groupID, "Gemeinsame Nordkette-Parkgruppe")
check(MountainParking.rule(name: "Umbenannt", seedKey: "Patscherkofelbahn Igls")?.groupID == "patscherkofel", "Stabiler Seed-Schlüssel")
check(MountainParking.rule(name: "Andere Bergbahn")?.suggestedAmount == nil, "Andere Bahnen ohne unbestätigten Tarif")
check(BonusAmounts.parse("-6") == nil, "Negative Eingabe abgelehnt")
check(BonusAmounts.parse("6,35") == 6.35, "Komma-Eingabe")
check(BonusAmounts.parse("6.35") == 6.35, "Punkt-Eingabe")
check(BonusAmounts.parse("6,351") == nil, "Mehr als zwei Nachkommastellen abgelehnt")
check(BonusAmounts.parse("") == 0, "Leeres Parkfeld bleibt null")
print("\(checks) ParkingSavings-Prüfungen erfolgreich")
