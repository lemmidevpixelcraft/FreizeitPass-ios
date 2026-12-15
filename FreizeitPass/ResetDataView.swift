//
//  ResetDataView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 19.06.26.
//


import SwiftUI
import SwiftData

struct ResetDataView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var facilities: [Facility]
    @Query private var visits: [Visit]
    @State private var showConfirm = false

    var body: some View {
        Form {
            Section {
                Text("Hier kannst du Daten löschen. Das lässt sich nicht rückgängig machen.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Nur Besuche löschen (\(visits.count))") {
                Button("Alle Besuche löschen", role: .destructive) {
                    for v in visits { context.delete(v) }
                }
            }
            Section("Alles zurücksetzen") {
                Button("Einrichtungen + Besuche löschen", role: .destructive) {
                    showConfirm = true
                }
            }
        }
        .navigationTitle("Daten zurücksetzen")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Wirklich alles löschen?", isPresented: $showConfirm) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                for v in visits { context.delete(v) }
                for f in facilities { context.delete(f) }
            }
        } message: {
            Text("Alle Einrichtungen und Besuche werden entfernt. Beim nächsten Start werden die Standard-Einrichtungen neu geladen.")
        }
    }
}