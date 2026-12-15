import SwiftUI

struct ParkingSavingsSection: View {
    let rule: MountainParkingRule?
    @Binding var enabled: Bool
    @Binding var amountText: String
    var alreadyRecorded: Bool = false

    var body: some View {
        Section {
            Toggle("parking_used", isOn: $enabled)
            if enabled {
                HStack {
                    Text("parking_amount_label")
                    Spacer()
                    TextField("0,00", text: $amountText)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110)
                }
                if let suggestedAmount = rule?.suggestedAmount {
                    Button {
                        amountText = String(format: "%.2f", suggestedAmount)
                    } label: {
                        Text(String(format: NSLocalizedString("parking_use_suggestion %@", comment: ""), BonusAmounts.format(suggestedAmount)))
                    }
                }
                if BonusAmounts.parse(amountText) == nil {
                    Text("bonus_amount_invalid").font(.caption).foregroundStyle(.orange)
                }
                if alreadyRecorded {
                    Label("parking_already_recorded", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            if let source = rule?.sourceURL, let url = URL(string: source) {
                Link(destination: url) { Label("parking_conditions_link", systemImage: "info.circle") }
                    .font(.caption)
            }
        } header: {
            Label("parking_section", systemImage: "parkingsign.circle.fill")
        } footer: {
            VStack(alignment: .leading, spacing: 5) {
                if let rule { Text(LocalizedStringKey(rule.hintKey)) }
                Text("parking_per_visit_hint")
            }
        }
    }
}
