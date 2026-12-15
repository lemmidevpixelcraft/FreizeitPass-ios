//
//  TripExport.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 21.06.26.
//


//
//  TripExport.swift
//  FreizeitPass
//
//  Export von Ausflügen: in den iOS-Kalender (EventKit) oder als .ics-Datei.
//

import Foundation
import EventKit
import SwiftData

enum TripExport {

    // MARK: - iOS-Kalender (EventKit)

    /// Fügt einen Ausflug zum iOS-Standardkalender hinzu. Gibt Erfolg zurück.
    @MainActor
    static func addToCalendar(_ trip: Trip) async -> Bool {
        let store = EKEventStore()
        let granted = await requestAccess(store)
        guard granted else { return false }

        let event = EKEvent(eventStore: store)
        event.title = trip.facilityName
        event.notes = trip.note.isEmpty ? NSLocalizedString("export_event_note", comment: "") : trip.note
        // Ganztägig am Ausflugstag
        event.startDate = Calendar.current.startOfDay(for: trip.date)
        event.endDate = Calendar.current.date(byAdding: .day, value: 1, to: event.startDate) ?? event.startDate
        event.isAllDay = true
        if trip.facilityLat != 0 {
            event.location = "\(trip.facilityName) (\(trip.facilityLat), \(trip.facilityLon))"
        }
        event.calendar = store.defaultCalendarForNewEvents

        do {
            try store.save(event, span: .thisEvent)
            return true
        } catch {
            return false
        }
    }

    private static func requestAccess(_ store: EKEventStore) async -> Bool {
        if #available(iOS 17.0, *) {
            return (try? await store.requestWriteOnlyAccessToEvents()) ?? false
        } else {
            return await withCheckedContinuation { cont in
                store.requestAccess(to: .event) { granted, _ in cont.resume(returning: granted) }
            }
        }
    }

    // MARK: - .ics-Datei

    /// Erzeugt eine .ics-Datei für einen oder mehrere Ausflüge und gibt die URL zurück.
    static func makeICS(for trips: [Trip]) -> URL? {
        guard !trips.isEmpty else { return nil }
        var lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//FreizeitPass//DE",
            "CALSCALE:GREGORIAN"
        ]
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd"
        fmt.timeZone = TimeZone(identifier: "Europe/Vienna")
        let stampFmt = DateFormatter()
        stampFmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        stampFmt.timeZone = TimeZone(identifier: "UTC")

        for trip in trips {
            let start = fmt.string(from: trip.date)
            let end = fmt.string(from: Calendar.current.date(byAdding: .day, value: 1, to: trip.date) ?? trip.date)
            let uid = "\(trip.persistentModelID.hashValue)@freizeitpass"
            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(uid)")
            lines.append("DTSTAMP:\(stampFmt.string(from: Date()))")
            lines.append("DTSTART;VALUE=DATE:\(start)")
            lines.append("DTEND;VALUE=DATE:\(end)")
            lines.append("SUMMARY:\(escape(trip.facilityName))")
            if !trip.note.isEmpty { lines.append("DESCRIPTION:\(escape(trip.note))") }
            if trip.facilityLat != 0 {
                lines.append("GEO:\(trip.facilityLat);\(trip.facilityLon)")
            }
            lines.append("END:VEVENT")
        }
        lines.append("END:VCALENDAR")

        let content = lines.joined(separator: "\r\n")
        let filename = trips.count == 1 ? "Ausflug.ics" : "Ausfluege.ics"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}

import SwiftUI

// Teilen-Sheet für die .ics-Datei
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
