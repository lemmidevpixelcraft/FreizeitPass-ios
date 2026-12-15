//
//  Notifications.swift
//  FreizeitPass
//
//  Lokale Benachrichtigungen: Ausflugs-Erinnerungen + täglicher Morgen-Tipp.
//  Alles on-device (keine Server). Wetter ist der zum Planungszeitpunkt
//  gespeicherte Snapshot bzw. wird beim App-Start neu eingeplant.
//

import Foundation
import UserNotifications
import SwiftData

enum NotificationManager {

    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch { return false }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    // MARK: - Ausflugs-Erinnerung (am Ausflugstag, morgens)

    static func scheduleTripReminder(for trip: Trip, hour: Int, minute: Int) {
        let center = UNUserNotificationCenter.current()
        if trip.reminderIdentifier.isEmpty { trip.reminderIdentifier = "trip-" + UUID().uuidString }
        let id = trip.reminderIdentifier

        var comps = Calendar.current.dateComponents([.year, .month, .day], from: trip.date)
        comps.hour = hour; comps.minute = minute
        guard let fireDate = Calendar.current.date(from: comps), fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = tripTitle(for: trip)
        content.body = tripBody(for: trip)
        content.sound = .default
        content.userInfo = ["freizeitpassTripID": id]

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
            repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    struct TripReminderReference: Sendable {
        let identifier: String
        let legacyIdentifier: String
        let date: Date
        let facilityName: String
        init(_ trip: Trip) {
            identifier = trip.reminderIdentifier
            legacyIdentifier = "trip-\(trip.persistentModelID.hashValue)"
            date = trip.date
            facilityName = trip.facilityName
        }
    }

    static func cancelTripReminder(for trip: Trip) {
        cancelTripReminder(TripReminderReference(trip))
    }

    static func cancelTripReminder(_ reference: TripReminderReference) {
        let center = UNUserNotificationCenter.current()
        let ids = [reference.identifier, reference.legacyIdentifier].filter { !$0.isEmpty }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        // Migrate cancellation for notifications created by older app versions.
        // Those used a randomized hash and cannot be identified by hash after restarting.
        center.getPendingNotificationRequests { requests in
            let legacy = requests.filter { request in
                guard request.identifier.hasPrefix("trip-"),
                      request.content.userInfo["freizeitpassTripID"] == nil,
                      !reference.facilityName.isEmpty,
                      request.content.body.contains(reference.facilityName),
                      let trigger = request.trigger as? UNCalendarNotificationTrigger,
                      let triggerDate = Calendar.current.date(from: trigger.dateComponents) else { return false }
                return Calendar.current.isDate(triggerDate, inSameDayAs: reference.date)
            }.map { $0.identifier }
            center.removePendingNotificationRequests(withIdentifiers: legacy)
        }
    }

    // Kreative, kategorie-abhängige Texte
    private static func tripTitle(for trip: Trip) -> String {
        switch trip.category {
        case .bergbahn: return "🏔️ " + NSLocalizedString("notif_trip_ski_title", comment: "")
        case .schwimmbad: return "🏊 " + NSLocalizedString("notif_trip_swim_title", comment: "")
        case .eislaufen: return "⛸️ " + NSLocalizedString("notif_trip_ice_title", comment: "")
        case .museum: return "🎨 " + NSLocalizedString("notif_trip_culture_title", comment: "")
        //case .sauna: return "🧖 " + NSLocalizedString("notif_trip_sauna_title", comment: "")
        default: return "🎟️ " + NSLocalizedString("notif_trip_generic_title", comment: "")
        }
    }

    private static func tripBody(for trip: Trip) -> String {
        var parts: [String] = []
        let name = trip.facilityName
        switch trip.category {
        case .bergbahn:
            parts.append(String(format: NSLocalizedString("notif_trip_ski_body %@", comment: ""), name))
        case .schwimmbad:
            parts.append(String(format: NSLocalizedString("notif_trip_swim_body %@", comment: ""), name))
        case .eislaufen:
            parts.append(String(format: NSLocalizedString("notif_trip_ice_body %@", comment: ""), name))
        default:
            parts.append(String(format: NSLocalizedString("notif_trip_generic_body %@", comment: ""), name))
        }
        if let code = trip.weatherCode {
            let label = WeatherGlyph.label(for: code)
            if let tmax = trip.weatherTempMax {
                parts.append("· \(label), \(Int(tmax))°")
            } else {
                parts.append("· \(label)")
            }
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Täglicher Morgen-Tipp (wiederkehrend)

    static func scheduleMorningTip(hour: Int, minute: Int, hasTripToday: Bool, tripName: String?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["morning-tip"])

        let content = UNMutableNotificationContent()
        content.title = "☀️ " + NSLocalizedString("notif_morning_title", comment: "")
        if hasTripToday, let tripName {
            content.body = String(format: NSLocalizedString("notif_morning_with_trip %@", comment: ""), tripName)
        } else {
            content.body = NSLocalizedString("notif_morning_generic", comment: "")
        }
        content.sound = .default

        var comps = DateComponents(); comps.hour = hour; comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        center.add(UNNotificationRequest(identifier: "morning-tip", content: content, trigger: trigger))
    }

    static func cancelMorningTip() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["morning-tip"])
    }

    // Alle Ausflugs-Erinnerungen entfernen (Präfix "trip-")
    static func cancelAllTripReminders() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ids = requests.map { $0.identifier }.filter { $0.hasPrefix("trip-") }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
