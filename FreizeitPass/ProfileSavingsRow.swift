import SwiftUI

/// Used by both visit forms so the individual amounts are visible and editable.
struct ProfileSavingsRow: View {
    let name: String
    @Binding var amountText: String
    var parkingShare: Double = 0
    var showsName = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsName { Text(name).font(.subheadline.weight(.semibold)) }
            HStack {
                Text("profile_admission_amount")
                Spacer()
                EditableAdmissionAmountField(amountText: $amountText, profileName: name)
            }
            if let amount = BonusAmounts.parse(amountText) {
                if parkingShare > 0 {
                    HStack {
                        Text("profile_parking_share")
                        Spacer()
                        Text(BonusAmounts.format(parkingShare))
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("profile_visit_total")
                        Spacer()
                        Text(BonusAmounts.format(BonusAmounts.total([amount, parkingShare])))
                    }
                    .font(.caption.weight(.semibold))
                }
            } else {
                Text("bonus_amount_invalid").font(.caption).foregroundStyle(.orange)
            }
        }
    }
}

/// A visible editing affordance shared by profile and unassigned visit amounts.
/// Changes only the amount recorded for this visit, never the facility tariff.
struct EditableAdmissionAmountField: View {
    @Binding var amountText: String
    var profileName: String? = nil
    @FocusState private var focused: Bool

    private var accessibilityTitle: String {
        if let profileName {
            return String(format: NSLocalizedString("profile_amount_for %@", comment: ""), profileName)
        }
        return NSLocalizedString("saved_entry_label", comment: "")
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "pencil")
                .font(.caption).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            TextField("0", text: $amountText)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.weight(.semibold)).monospacedDigit()
                .focused($focused)
                .accessibilityLabel(Text(accessibilityTitle))
                .accessibilityHint(Text("visit_admission_edit_hint"))
            Text("€").font(.subheadline).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .frame(width: 132).frame(minHeight: 44)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(Color.accentColor.opacity(focused ? 0.65 : 0.22), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture { focused = true }
    }
}
