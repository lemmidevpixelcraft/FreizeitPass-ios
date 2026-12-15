//
//  WelcomeView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 13.07.26.
//


//
//  WelcomeView.swift
//  FreizeitPass
//
//  Kurze Willkommens-/Info-Seite beim ersten Start: was die App macht,
//  Datenschutz-Kurzinfo und der Hinweis zur Unabhängigkeit vom Freizeitticket.
//

import SwiftUI

struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme
    var onFinish: () -> Void = {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Kopf
                    VStack(spacing: 12) {
                        ZStack {
                            Circle().fill(theme.heroRich).frame(width: 88, height: 88)
                                .shadow(color: theme.c2.opacity(0.4), radius: 12, y: 6)
                            Image(systemName: "ticket.fill").font(.system(size: 40)).foregroundStyle(.white)
                        }
                        Text("welcome_title").font(.title.bold())
                        Text("welcome_subtitle").font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)

                    // Features
                    VStack(alignment: .leading, spacing: 16) {
                        featureRow("plus.circle.fill", "welcome_f1_title", "welcome_f1_body", .green)
                        featureRow("chart.pie.fill", "welcome_f2_title", "welcome_f2_body", .blue)
                        featureRow("map.fill", "welcome_f3_title", "welcome_f3_body", .orange)
                        featureRow("tag.fill", "welcome_f4_title", "welcome_f4_body", .purple)
                    }
                    .padding()
                    .background(theme.c1.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))

                    // Datenschutz-Kurzinfo
                    infoCard(icon: "lock.shield.fill", title: "welcome_privacy_title",
                             body: "welcome_privacy_body", tint: .blue)

                    // Unabhängigkeits-Hinweis
                    infoCard(icon: "info.circle.fill", title: "welcome_independent_title",
                             body: "welcome_independent_body", tint: .orange)

                    // Button
                    Button {
                        onFinish(); dismiss()
                    } label: {
                        Text("welcome_start").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                            .foregroundStyle(.white)
                            .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .padding(.top, 4)

                    Text("welcome_footer").font(.caption2).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(true)
        }
    }

    private func featureRow(_ icon: String, _ title: LocalizedStringKey, _ body: LocalizedStringKey, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(color).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(body).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func infoCard(icon: String, title: LocalizedStringKey, body: LocalizedStringKey, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(body).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}