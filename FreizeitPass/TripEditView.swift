//
//  TripEditView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 28.07.26.
//


//
//  TripEditView.swift
//  FreizeitPass
//
//  Bearbeiten eines geplanten oder vergangenen Ausflugs (Datum, Notiz, löschen).
//

import SwiftUI
import SwiftData

struct TripEditView: View {
    @Bindable var trip: Trip
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @EnvironmentObject private var settings: AppSettings
    @State private var saveError = false
    @State private var date = Date()
    @State private var note = ""
    @State private var showDeleteConfirm = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Image(systemName: trip.category.symbol)
                            .foregroundStyle(.secondary)
                        Text(trip.facilityName).font(.headline)
                    }
                }

                DatePicker("date_label", selection: $date, displayedComponents: .date)

                Section("trip_note_section") {
                    TextField("trip_note_placeholder", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                }

                Section {
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("delete", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("trip_edit_title")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .onAppear {
                guard !loaded else { return }
                date = trip.date
                note = trip.note
                loaded = true
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("save") { save() } }
            }
            .alert("trip_delete_title", isPresented: $showDeleteConfirm) {
                Button("delete", role: .destructive) {
                    do { try TripManagement.delete(trip, context: context); dismiss() }
                    catch { saveError = true }
                }
                Button("cancel", role: .cancel) {}
            } message: { Text("trip_delete_message") }
            .alert("trip_save_error", isPresented: $saveError) {
                Button("done", role: .cancel) {}
            }
        }
    }

    private func save() {
        let oldReminder = NotificationManager.TripReminderReference(trip)
        trip.date = date
        trip.note = note
        do { try context.save() }
        catch { context.rollback(); saveError = true; return }
        NotificationManager.cancelTripReminder(oldReminder)
        if settings.tripRemindersEnabled && !trip.isPast {
            NotificationManager.scheduleTripReminder(for: trip,
                hour: settings.tripReminderHour, minute: settings.tripReminderMinute)
            trip.reminderScheduled = true
        } else {
            trip.reminderScheduled = false
        }
        try? context.save()
        dismiss()
    }
}