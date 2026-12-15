//
//  UpdateChecker.swift
//  FreizeitPass
//
//  Prüft über die iTunes-Lookup-API, ob im App Store eine neuere Version
//  vorliegt, und zeigt ein schönes Popup. Erst aktiv, sobald die App
//  veröffentlicht ist (vorher liefert die API nichts).
//
//  WICHTIG: bundleId unten auf deine echte Bundle-ID setzen!
//

import SwiftUI
import Combine

@MainActor
final class UpdateChecker: ObservableObject {
    // <-- deine echte Bundle-ID
    private let bundleId = "lemmidevpixelcraft.FreizeitPass"

    @Published var updateAvailable = false
    @Published var storeVersion = ""
    @Published var releaseNotes = ""
    @Published var trackURL = ""

    private struct Lookup: Codable {
        struct Result: Codable {
            let version: String
            let releaseNotes: String?
            let trackViewUrl: String
        }
        let resultCount: Int
        let results: [Result]
    }

    func check() async {
        guard let url = URL(string: "https://itunes.apple.com/lookup?bundleId=\(bundleId)&country=at") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(Lookup.self, from: data)
            guard let r = decoded.results.first else { return }
            let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            if isNewer(r.version, than: current) {
                storeVersion = r.version
                releaseNotes = r.releaseNotes ?? ""
                trackURL = r.trackViewUrl
                updateAvailable = true
            }
        } catch {
            // still – kein Update-Banner bei Netzwerkfehler
        }
    }

    private func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}

// Cooles Update-Popup
struct UpdateSheet: View {
    @Environment(\.theme) var theme
    @Environment(\.dismiss) var dismiss
    let version: String
    let notes: String
    let urlString: String

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    updateHeader
                    if !notes.isEmpty {
                        Text(notes)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(24)
                            .textSelection(.enabled)
                    }
                }
                .frame(width: min(600, max(0, geometry.size.width)))
                .frame(width: geometry.size.width, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                updateActions
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var updateHeader: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 42))
                .accessibilityHidden(true)
            Text("update_title").font(.title2.bold())
            Text(String(format: NSLocalizedString("update_version %@", comment: ""), version))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
        // A background follows the text's height. A gradient inside a ZStack
        // would ask for all available space and push the actions off screen.
        .background(theme.hero)
    }

    private var updateActions: some View {
        VStack(spacing: 8) {
            Link(destination: URL(string: urlString) ?? URL(string: "https://apps.apple.com")!) {
                Text("update_now")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, 6)
                    .foregroundStyle(.white)
                    .background(theme.hero, in: RoundedRectangle(cornerRadius: 16))
            }
            Button("update_later") { dismiss() }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }
}
