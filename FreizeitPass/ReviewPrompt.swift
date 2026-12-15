//
//  ReviewPrompt.swift
//  FreizeitPass
//
//  Bewertungsanfrage nach einem positiven Moment.
//
//  Grundsätze:
//   • Nur nach einem Erfolgserlebnis fragen (10. Besuch, Ticket amortisiert),
//     nie mitten in einer Aufgabe und nie beim ersten Start.
//   • Jeder Anlass wird höchstens EINMAL verwendet.
//   • Mindestens 90 Tage Abstand zwischen zwei Anfragen.
//   • Kurze Verzögerung, damit die Oberfläche vorher zur Ruhe kommt.
//
//  Apple begrenzt zusätzlich auf drei Dialoge pro Jahr und entscheidet selbst,
//  ob er erscheint. Ein Aufruf ist also nie eine Garantie – deshalb wird auch
//  nichts angezeigt, was auf den Dialog hinweist.
//

import SwiftUI
import StoreKit

enum ReviewMilestone: String, CaseIterable {
    case tenthVisit      = "milestone.tenthVisit"
    case paidOff         = "milestone.paidOff"
}

enum ReviewPrompt {
    private static let lastAskedKey = "reviewLastAsked"
    private static let minimumDaysBetween = 90.0

    /// Wurde für diesen Anlass schon gefragt?
    private static func alreadyUsed(_ milestone: ReviewMilestone) -> Bool {
        UserDefaults.standard.bool(forKey: milestone.rawValue)
    }

    private static func markUsed(_ milestone: ReviewMilestone) {
        UserDefaults.standard.set(true, forKey: milestone.rawValue)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastAskedKey)
    }

    /// Ist der Mindestabstand seit der letzten Anfrage eingehalten?
    private static var abstandEingehalten: Bool {
        let last = UserDefaults.standard.double(forKey: lastAskedKey)
        guard last > 0 else { return true }
        let days = (Date().timeIntervalSince1970 - last) / 86_400
        return days >= minimumDaysBetween
    }

    /// Prüft, ob gefragt werden darf – und merkt sich den Anlass.
    static func shouldAsk(for milestone: ReviewMilestone) -> Bool {
        guard !alreadyUsed(milestone), abstandEingehalten else { return false }
        markUsed(milestone)
        return true
    }
}

// MARK: - Einbindung als Modifier

private struct ReviewPromptModifier: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    let visitCount: Int
    let isPaidOff: Bool

    func body(content: Content) -> some View {
        content.task(id: "\(visitCount)-\(isPaidOff)") {
            // Reihenfolge: Amortisation ist der stärkere Moment.
            let milestone: ReviewMilestone?
            if isPaidOff {
                milestone = .paidOff
            } else if visitCount >= 10 {
                milestone = .tenthVisit
            } else {
                milestone = nil
            }

            guard let milestone, ReviewPrompt.shouldAsk(for: milestone) else { return }

            // Kurz warten, damit Übersicht und Animationen fertig sind.
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            requestReview()
        }
    }
}

extension View {
    /// Fragt nach einer Bewertung, sobald ein Erfolgsmoment erreicht ist.
    /// - Parameters:
    ///   - visitCount: erfasste Besuche der laufenden Saison
    ///   - isPaidOff: Ticket bereits amortisiert
    func reviewPrompt(visitCount: Int, isPaidOff: Bool) -> some View {
        modifier(ReviewPromptModifier(visitCount: visitCount, isPaidOff: isPaidOff))
    }
}
