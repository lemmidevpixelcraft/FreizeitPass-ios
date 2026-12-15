//
//  DataUpdateViews.swift
//  FreizeitPass
//
//  Anzeige eines Update-Ergebnisses (nach manueller Prüfung / Popup) und der
//  vollständige Änderungsverlauf in den Einstellungen.
//

import SwiftUI
import SwiftData

// MARK: - Ergebnis eines einzelnen Updates (Sheet)

struct UpdateReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme
    let report: RemoteData.ChangeReport

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 20) {
                        stat(count: report.added.count, label: "changes_added", color: .green, icon: "plus.circle.fill")
                        stat(count: report.updated.count, label: "changes_updated", color: .blue, icon: "arrow.triangle.2.circlepath")
                        stat(count: report.removed.count, label: "changes_removed", color: .orange, icon: "minus.circle.fill")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                if !report.added.isEmpty {
                    Section("changes_added") {
                        ForEach(report.added, id: \.self) { Label($0, systemImage: "plus").foregroundStyle(.green) }
                    }
                }
                if !report.updated.isEmpty {
                    Section("changes_updated") {
                        ForEach(report.updated, id: \.self) { Label($0, systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.blue) }
                    }
                }
                if !report.removed.isEmpty {
                    Section("changes_removed") {
                        ForEach(report.removed, id: \.self) { Label($0, systemImage: "minus").foregroundStyle(.orange) }
                    }
                }
            }
            .navigationTitle("update_found_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } }
            }
        }
    }

    private func stat(count: Int, label: LocalizedStringKey, color: Color, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title2).foregroundStyle(color)
            Text("\(count)").font(.title3.bold())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Vollständiger Änderungsverlauf

struct DataHistoryView: View {
    @Environment(\.theme) var theme
    @Query(sort: \DataUpdateLog.date, order: .reverse) private var logs: [DataUpdateLog]

    var body: some View {
        Group {
            if logs.isEmpty {
                ContentUnavailableView("history_empty_title", systemImage: "clock.arrow.circlepath",
                                       description: Text("history_empty_msg"))
            } else {
                List {
                    ForEach(logs) { log in
                        Section {
                            if !log.addedList.isEmpty {
                                DisclosureGroup {
                                    ForEach(log.addedList, id: \.self) { Text($0).font(.callout) }
                                } label: {
                                    Label("changes_added \(log.added)", systemImage: "plus.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                            if !log.updatedList.isEmpty {
                                DisclosureGroup {
                                    ForEach(log.updatedList, id: \.self) { Text($0).font(.callout) }
                                } label: {
                                    Label("changes_updated \(log.updated)", systemImage: "arrow.triangle.2.circlepath")
                                        .foregroundStyle(.blue)
                                }
                            }
                            if !log.removedList.isEmpty {
                                DisclosureGroup {
                                    ForEach(log.removedList, id: \.self) { Text($0).font(.callout) }
                                } label: {
                                    Label("changes_removed \(log.removed)", systemImage: "minus.circle.fill")
                                        .foregroundStyle(.orange)
                                }
                            }
                        } header: {
                            Text(log.date, format: .dateTime.day().month().year().hour().minute())
                        }
                    }
                }
            }
        }
        .navigationTitle("data_history")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Animierter Update-Button

struct UpdateCheckButton: View {
    @Environment(\.theme) var theme
    let isChecking: Bool
    let isConfigured: Bool
    let action: () -> Void

    @State private var rotate = false
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(isConfigured ? theme.heroRich : LinearGradient(colors: [.gray, .gray],
                                                                            startPoint: .top, endPoint: .bottom))
                        .frame(width: 44, height: 44)
                        .shadow(color: theme.c2.opacity(isConfigured ? 0.4 : 0), radius: pulse ? 10 : 5, y: 3)
                    Image(systemName: isChecking ? "arrow.triangle.2.circlepath" : "icloud.and.arrow.down.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(isChecking && rotate ? 360 : 0))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("remote_check").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(isChecking ? "remote_checking_now" : "remote_check_sub")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isChecking {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(theme.c1.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isConfigured ? theme.c2.opacity(pulse ? 0.5 : 0.2) : Color.clear, lineWidth: 1.5)
                    )
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .disabled(isChecking || !isConfigured)
        .onChange(of: isChecking) { _, checking in
            if checking {
                withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { rotate = true }
            } else {
                rotate = false
            }
        }
        .onAppear {
            if isConfigured {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { pulse = true }
            }
        }
    }
}
