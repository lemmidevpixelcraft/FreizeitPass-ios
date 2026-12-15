// Stand 09.10.2026: production helpers and Visit computed members.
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

// These computed members are copied unchanged from the current Visit model.
// Only the stored properties use a Foundation fixture instead of SwiftData.
struct VisitFixture {
    let profileNames: String
    let profileSavings: String
    let savedAmount: Double
    var parkingSavedAmount: Double = 0
    var effectiveParkingSavedAmount: Double {
        VisitSavings.parking(total: savedAmount, parking: parkingSavedAmount)
    }
    var profileList: [String] {
        VisitSavings.normalizedProfileNames(profileNames.split(separator: ",").map { String($0) })
    }

    func includesProfile(named name: String) -> Bool {
        profileList.contains(VisitSavings.normalizedProfileName(name))
    }

    // gespeicherte Pro-Profil-Beträge als Dictionary
    var profileSavingsMap: [String: Double] {
        VisitSavings.decodeAdmissionShares(profileSavings)
    }
    var resolvedProfileAdmissionSavings: [String: Double] {
        VisitSavings.resolvedAdmissionShares(total: savedAmount, parking: effectiveParkingSavedAmount,
                                            names: profileList, stored: profileSavingsMap)
    }
    // gesparte Summe für ein bestimmtes Profil (Pro-Profil-Wert, sonst gleichmäßig aufgeteilt)
    func saved(for profileName: String) -> Double {
        VisitSavings.profileAmount(name: profileName, names: profileList, admissionShares: profileSavingsMap,
                                   total: savedAmount, parking: effectiveParkingSavedAmount)
    }
}

var checks = 0
func check(_ value: @autoclosure () -> Bool, _ label: String) {
    checks += 1
    if !value() { fatalError("FAILED: \(label)") }
}
func near(_ actual: Double, _ expected: Double) -> Bool { abs(actual - expected) < 0.000001 }
check(VisitSavings.normalizedProfileName("Tanja ") == "Tanja", "autofill trailing space")
check(VisitSavings.normalizedProfileName("  Anton \n") == "Anton", "edges and newline")
check(VisitSavings.normalizedProfileName("\u{00a0}Tanja\u{00a0}") == "Tanja", "nonbreaking space")
check(VisitSavings.normalizedProfileName("Anna Maria ") == "Anna Maria", "internal spaces preserved")
check(VisitSavings.normalizedProfileName("Jose\u{0301} ") == "José", "unicode composition")
check(VisitSavings.normalizedProfileNames(["Anton", "Anton ", " Tanja", " "]) == ["Anton", "Tanja"], "canonical participants")

let hafelekar = VisitFixture(profileNames: "Anton , Tanja ",
                            profileSavings: "Tanja =56.0\nAnton =56.0", savedAmount: 112)
let patscherkofel = VisitFixture(profileNames: "Anton , Tanja ",
                                profileSavings: "Tanja =33.0\nAnton =33.0", savedAmount: 66)
for name in ["Tanja", "Tanja ", " Anton", "Anton "] {
    check(near(hafelekar.saved(for: name), 56), "legacy admission: \(name.debugDescription)")
    check(near(patscherkofel.saved(for: name), 33), "legacy second admission: \(name.debugDescription)")
    check(near(BonusAmounts.total([hafelekar.saved(for: name), patscherkofel.saved(for: name)]), 89), "reported two visits: \(name.debugDescription)")
    check(hafelekar.includesProfile(named: name), "visit count and share filter: \(name.debugDescription)")
}
check(hafelekar.savedAmount + patscherkofel.savedAmount == 178, "overall savings unchanged")
check(hafelekar.saved(for: "Other") == 0, "absent participant")
check(hafelekar.saved(for: "tanja") == 0, "different legacy names not folded together")
check(hafelekar.profileSavings == "Tanja =56.0\nAnton =56.0", "reading does not rewrite stored data")
check(hafelekar.profileList == ["Anton", "Tanja"], "model canonical participant list")

let fallback = VisitFixture(profileNames: "Anton , Tanja ", profileSavings: "", savedAmount: 112)
check(fallback.saved(for: "Tanja ") == 56, "legacy fallback matches raw profile name")
let car = VisitFixture(profileNames: "Anton , Tanja ", profileSavings: "Anton =56\nTanja =56", savedAmount: 118, parkingSavedAmount: 6)
check(car.saved(for: "Tanja ") == 59, "parking included once per share")
check(car.saved(for: "Anton ") + car.saved(for: "Tanja ") == 118, "parking total conserved")
check(VisitSavings.shares(amount: 6, names: ["Anton ", "Tanja "])["Tanja"] == 3, "add form parking lookup")
let partial = VisitFixture(profileNames: "Anton , Tanja ", profileSavings: "Anton =30", savedAmount: 50)
check(partial.saved(for: "Anton ") == 30 && partial.saved(for: "Tanja ") == 20, "partial old map")
check(VisitSavings.encodeAdmissionShares(["Anton ": 56, "Tanja ": 56]) == "Anton=56.0\nTanja=56.0", "new entries store canonical keys")
check(VisitSavings.decodeAdmissionShares("Tanja =56\r\nAnton =56\r\n") == ["Tanja": 56, "Anton": 56], "windows backup lines")
check(VisitSavings.decodeAdmissionShares("Tanja=20\nTanja =30")["Tanja"] == 50, "canonical aliases preserve amounts")
check(VisitSavings.decodeAdmissionShares("=20\nAnton=-1\nTanja=nan\ninvalid").isEmpty, "invalid stored rows")

let renamed = VisitSavings.renamedProfileAssignment(names: hafelekar.profileList, amounts: hafelekar.profileSavingsMap,
                                                   from: "Tanja ", to: " Tanja N. ")
check(renamed.names == ["Anton", "Tanja N."], "rename participants")
check(renamed.amounts == ["Anton": 56, "Tanja N.": 56], "rename exact amounts")
let renamedVisit = VisitFixture(profileNames: renamed.names.joined(separator: ", "),
                               profileSavings: VisitSavings.encodeAdmissionShares(renamed.amounts), savedAmount: 112)
check(renamedVisit.saved(for: "Tanja N.") == 56, "renamed profile retains old visit")
check(renamedVisit.saved(for: "Tanja") == 0, "old name removed after deliberate rename")
check(renamedVisit.saved(for: "Anton") == 56, "other participant unchanged")
let cleaned = VisitSavings.renamedProfileAssignment(names: ["Tanja ", "Anton "], amounts: ["Tanja ": 56, "Anton ": 56], from: "Tanja ", to: "Tanja")
check(cleaned.names == ["Anton", "Tanja"] && cleaned.amounts["Tanja"] == 56, "manual whitespace cleanup")
let noStored = VisitSavings.renamedProfileAssignment(names: ["Tanja", "Anton"], amounts: [:], from: "Tanja", to: "Tanja N.")
check(noStored.amounts.isEmpty, "rename without exact values keeps legacy fallback")
check(noStored.names == ["Anton", "Tanja N."], "rename fallback participants")
let unrelated = VisitSavings.renamedProfileAssignment(names: ["Anton"], amounts: ["Anton": 33], from: "Tanja", to: "Tanja N.")
check(unrelated.names == ["Anton"] && unrelated.amounts == ["Anton": 33], "unrelated visit unchanged")
let normalizedImportNames = Set(["Tanja ", "Anton"].map { VisitSavings.normalizedProfileName($0).lowercased() })
check(normalizedImportNames.contains(VisitSavings.normalizedProfileName(" Tanja").lowercased()), "backup profile alias recognised")
print("Passed \(checks) name-normalization checks")
