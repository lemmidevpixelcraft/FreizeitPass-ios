//
//  Paywall.swift
//  FreizeitPass
//
//  Freemium-Gating: Basis gratis, einmaliger Pro-Kauf schaltet Extras frei.
//  Pro-Features: mehrere Ticket-Profile, Detail-Statistik, alle Themes,
//  Ausflugskalender & Benachrichtigungen.
//
//  Hinweis: Der eigentliche Kauf läuft über deine bestehende Store-Klasse
//  (StoreKit2). Diese Datei kümmert sich nur um Gating-Logik + Paywall-UI.
//

import SwiftUI

enum Pro {
    // Gratis erlaubt: 1 Ticket-Profil. Mehr -> Pro.
    static let freeProfileLimit = 1
    // Gratis erlaubt: diese Theme-IDs. Rest -> Pro.
    static let freeThemeIDs: Set<String> = ["alpine", "summer", "winter"]

    static func themeAllowed(_ id: String, isPro: Bool) -> Bool {
        isPro || freeThemeIDs.contains(id)
    }
}

// Welche Funktion wird beworben (für die Paywall-Überschrift)
enum ProFeature {
    case profiles, statistics, themes, calendar, notifications, photos, forecast, general

    var title: LocalizedStringKey {
        switch self {
        case .profiles: return "pro_feat_profiles_title"
        case .statistics: return "pro_feat_stats_title"
        case .themes: return "pro_feat_themes_title"
        case .calendar: return "pro_feat_calendar_title"
        case .notifications: return "pro_feat_notif_title"
        case .photos: return "pro_feat_photos_title"
        case .forecast: return "pro_feat_forecast_title"
        case .general: return "pro_feat_general_title"
        }
    }
}

struct PaywallView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store = Store()
    var highlighted: ProFeature = .general

    private let features: [(String, LocalizedStringKey, LocalizedStringKey)] = [
        ("nosign", "pro_list_noads_t", "pro_list_noads_d"),
        ("calendar", "pro_list_calendar_t", "pro_list_calendar_d"),
        ("cloud.sun.fill", "pro_list_forecast_t", "pro_list_forecast_d"),
        ("photo.fill", "pro_list_photos_t", "pro_list_photos_d"),
        ("person.2.fill", "pro_list_profiles_t", "pro_list_profiles_d"),
        ("chart.bar.xaxis", "pro_list_stats_t", "pro_list_stats_d"),
        ("paintpalette.fill", "pro_list_themes_t", "pro_list_themes_d"),
        ("bell.badge.fill", "pro_list_notif_t", "pro_list_notif_d"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Header
                VStack(spacing: 14) {
                    ZStack {
                        Circle().fill(.white.opacity(0.18)).frame(width: 96, height: 96)
                        // .bounce als Dauereffekt gibt es erst ab iOS 18
                        Group {
                            if #available(iOS 18.0, *) {
                                Image(systemName: "crown.fill")
                                    .font(.system(size: 46)).foregroundStyle(.white)
                                    .symbolEffect(.bounce)
                            } else {
                                Image(systemName: "crown.fill")
                                    .font(.system(size: 46)).foregroundStyle(.white)
                            }
                        }
                    }
                    Text("pro_title").font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(highlighted.title).font(.headline).foregroundStyle(.white.opacity(0.92))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 36)
                .background(theme.heroRich)

                // Feature-Liste
                VStack(spacing: 14) {
                    ForEach(features.indices, id: \.self) { i in
                        let f = features[i]
                        HStack(spacing: 14) {
                            Image(systemName: f.0).font(.title3).foregroundStyle(theme.c2)
                                .frame(width: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.1).font(.subheadline.weight(.semibold))
                                Text(f.2).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.success)
                        }
                        .padding().glassCard(corner: 16)
                    }
                }
                .padding(.horizontal)

                // Kauf-Button
                VStack(spacing: 12) {
                    Button {
                        Task { await store.purchasePro(settings: settings); if settings.isPro { dismiss() } }
                    } label: {
                        VStack(spacing: 2) {
                            Text("pro_unlock").font(.headline)
                            Text(store.proPriceText).font(.subheadline).opacity(0.9)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .foregroundStyle(.white)
                        .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 16))
                    }
                    Text("pro_once_note").font(.caption2).foregroundStyle(.secondary)
                    Button("restore_purchases") { Task { await store.restore(settings: settings); if settings.isPro { dismiss() } } }
                        .font(.footnote)
                }
                .padding()
            }
        }
        .background(AppBackground())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.title2)
                    .foregroundStyle(.white.opacity(0.9)).padding()
            }
        }
        .task { await store.loadProducts() }
    }
}

// Kleiner "PRO"-Badge für gesperrte Funktionen
struct ProBadge: View {
    @Environment(\.theme) var theme
    var body: some View {
        Text("PRO").font(.caption2.weight(.heavy))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(theme.heroRich, in: Capsule())
            .foregroundStyle(.white)
    }
}
