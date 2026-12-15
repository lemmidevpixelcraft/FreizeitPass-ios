import SwiftUI
import SwiftData

/// Common deletion path for calendar cards, history and the editor.
enum TripManagement {
    static func delete(_ trip: Trip, context: ModelContext) throws {
        let reminder = NotificationManager.TripReminderReference(trip)
        context.delete(trip)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        NotificationManager.cancelTripReminder(reminder)
    }
}

struct TripManagementMenu: View {
    let trip: Trip
    var onCalendar: (() async -> Void)? = nil
    var onShare: (() -> Void)? = nil
    var onRoute: (() -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var showEdit = false
    @State private var showDelete = false
    @State private var saveError = false

    var body: some View {
        Menu {
            Button { showEdit = true } label: { Label("edit", systemImage: "pencil") }
            if let onCalendar {
                Button { Task { await onCalendar() } } label: {
                    Label("export_to_ios_calendar", systemImage: "calendar.badge.plus")
                }
            }
            if let onShare {
                Button { onShare() } label: { Label("export_share_ics", systemImage: "square.and.arrow.up") }
            }
            if let onRoute {
                Button { onRoute() } label: { Label("route_there", systemImage: "car.fill") }
            }
            Button(role: .destructive) { showDelete = true } label: {
                Label("trip_delete_action", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill").font(.title2).foregroundStyle(theme.c2)
                .padding(6)
        }
        .accessibilityLabel(Text("trip_manage"))
        .sheet(isPresented: $showEdit) { TripEditView(trip: trip) }
        .alert("trip_delete_title", isPresented: $showDelete) {
            Button("cancel", role: .cancel) {}
            Button("delete", role: .destructive) {
                do { try TripManagement.delete(trip, context: context) }
                catch { saveError = true }
            }
        } message: { Text("trip_delete_message") }
        .alert("trip_save_error", isPresented: $saveError) {
            Button("done", role: .cancel) {}
        }
    }
}

/// Compact planned-trip row also used on the visits screen.
struct PlannedTripRow: View {
    let trip: Trip
    @State private var showEdit = false

    var body: some View {
        HStack {
            Button { showEdit = true } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label(trip.facilityName, systemImage: "calendar")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    Text(trip.date, format: .dateTime.day().month().year())
                        .font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            TripManagementMenu(trip: trip)
        }
        .sheet(isPresented: $showEdit) { TripEditView(trip: trip) }
    }
}
