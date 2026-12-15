//
//  GeocodeAllView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData

struct GeoLogEntry: Identifiable {
    let id = UUID()
    let name: String
    let success: Bool
}

struct GeocodeAllView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) var theme
    @Query private var facilities: [Facility]

    @State private var running = false
    @State private var done = 0
    @State private var total = 0
    @State private var finished = false
    @State private var log: [GeoLogEntry] = []
    @State private var currentName = ""

    private var missing: Int { facilities.filter { !$0.hasCoordinates && !$0.address.isEmpty }.count }
    private var successCount: Int { log.filter { $0.success }.count }
    private var failCount: Int { log.filter { !$0.success }.count }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 46)).foregroundStyle(.white)
                    .frame(width: 84, height: 84)
                    .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 22))
                    .shadow(color: theme.c2.opacity(0.4), radius: 10, y: 5)

                Text("geocode_all_title").font(.title3.bold())
                Text("geocode_all_desc").font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if running {
                    VStack(spacing: 8) {
                        ProgressView(value: Double(done), total: Double(max(total, 1))).tint(theme.c2)
                        Text("\(done) / \(total)").font(.headline).monospacedDigit()
                        if !currentName.isEmpty {
                            Label(currentName, systemImage: "location.magnifyingglass")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else if finished {
                    VStack(spacing: 6) {
                        Label("geocode_all_done", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green).font(.headline)
                        Text(String(format: NSLocalizedString("geocode_result %d %d", comment: ""), successCount, failCount))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    Text(String(format: NSLocalizedString("geocode_missing %d", comment: ""), missing))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button {
                        Task { await run() }
                    } label: {
                        Text("geocode_start").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                            .foregroundStyle(.white).background(theme.heroRich, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(missing == 0)
                }

                // Live-Protokoll
                if !log.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(log.reversed()) { entry in
                            HStack(spacing: 10) {
                                Image(systemName: entry.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(entry.success ? .green : .orange)
                                Text(entry.name).font(.subheadline).lineLimit(1)
                                Spacer()
                                Text(entry.success ? "geocode_ok" : "geocode_miss")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 7)
                            if entry.id != log.first?.id { Divider() }
                        }
                    }
                    .padding(.horizontal).padding(.vertical, 4).glassCard()
                }

                Text("geocode_note").font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("geocode_all")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }

    private func run() async {
        running = true; finished = false; log = []
        await GeoCoder.fillMissing(in: facilities, context: context) { d, t, name, success in
            done = d; total = t; currentName = name
            log.append(GeoLogEntry(name: name, success: success))
        }
        currentName = ""
        running = false; finished = true
    }
}
