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
