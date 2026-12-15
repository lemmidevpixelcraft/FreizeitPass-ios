//
//  HelpView.swift
//  FreizeitPass
//
//  Hilfeseite: erklärt die Funktionen in kurzen, aufklappbaren Abschnitten.
//  Bewusst als Nachschlagewerk gebaut – nicht als Tutorial, das man einmal
//  durchklickt und danach nie wiederfindet.
//

import SwiftUI

struct HelpView: View {
    @Environment(\.theme) var theme
    @State private var expanded: String?

    private struct Topic: Identifiable {
        let id: String
        let icon: String
        let title: LocalizedStringKey
        let body: LocalizedStringKey
    }

    private let topics: [Topic] = [
        .init(id: "start", icon: "flag.checkered",
              title: "help_start_t", body: "help_start_b"),
        .init(id: "visit", icon: "plus.circle.fill",
              title: "help_visit_t", body: "help_visit_b"),
        .init(id: "amort", icon: "chart.line.uptrend.xyaxis",
              title: "help_amort_t", body: "help_amort_b"),
        .init(id: "limits", icon: "exclamationmark.triangle.fill",
              title: "help_limits_t", body: "help_limits_b"),
        .init(id: "season", icon: "archivebox.fill",
              title: "help_season_t", body: "help_season_b"),
        .init(id: "profiles", icon: "person.2.fill",
              title: "help_profiles_t", body: "help_profiles_b"),
        .init(id: "weather", icon: "cloud.sun.fill",
              title: "help_weather_t", body: "help_weather_b"),
        .init(id: "trips", icon: "calendar",
              title: "help_trips_t", body: "help_trips_b"),
        .init(id: "bonus", icon: "tag.fill",
              title: "help_bonus_t", body: "help_bonus_b"),
        .init(id: "data", icon: "icloud.and.arrow.down",
              title: "help_data_t", body: "help_data_b"),
        .init(id: "privacy", icon: "lock.shield.fill",
              title: "help_privacy_t", body: "help_privacy_b"),
        .init(id: "pro", icon: "crown.fill",
              title: "help_pro_t", body: "help_pro_b")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("help_intro")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)

                ForEach(topics) { topic in
                    topicCard(topic)
                }

                // Unabhängigkeits-Hinweis wiederholen – gehört zur Erwartungshaltung
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                    Text("help_disclaimer")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                .padding(.top, 6)
            }
            .padding()
        }
        .navigationTitle("help_nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }

    private func topicCard(_ topic: Topic) -> some View {
        let isOpen = expanded == topic.id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expanded = isOpen ? nil : topic.id
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: topic.icon)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 9))
                    Text(topic.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                Text(topic.body)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
        .glassCard(corner: 16)
    }
}
