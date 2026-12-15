//
//  FreizeitWidget.swift
//  FreizeitWidgetExtension
//
//  Zwei Widgets:
//   - FreizeitWidget        (small/medium) – Ring + Kennzahlen
//   - FreizeitLargeWidget   (large)        – Ring + Details + Fortschrittsbalken
//
//  WICHTIG: Diese Datei NUR im Widget-Target.
//  WidgetBridge.swift in BEIDEN Targets.
//

import WidgetKit
import SwiftUI

// MARK: - Farben (lokal dupliziert, da Widget-Target Theme.swift evtl. nicht hat)

private enum WColor {
    static let teal   = Color(red: 0.07, green: 0.80, blue: 0.83)
    static let blue   = Color(red: 0.16, green: 0.50, blue: 0.95)
    static let indigo = Color(red: 0.36, green: 0.34, blue: 0.93)
    static let violet = Color(red: 0.58, green: 0.30, blue: 0.95)
    static let green  = Color(red: 0.20, green: 0.82, blue: 0.51)
    static let orange = Color(red: 1.00, green: 0.58, blue: 0.20)

    static let heroGrad = LinearGradient(colors: [teal, blue, indigo],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let successGrad = LinearGradient(colors: [green, teal],
                                            startPoint: .topLeading, endPoint: .bottomTrailing)
}

// MARK: - Entry & Provider

struct SavingsEntry: TimelineEntry {
    let date: Date
    let totalSaved: Double
    let ticketPrice: Double
    let visitCount: Int
    let lastVisitName: String
    let seasonEnd: Date?
    var progress: Double { ticketPrice > 0 ? min(1, totalSaved / ticketPrice) : 0 }
    var remaining: Double { max(0, ticketPrice - totalSaved) }
    var isPaidOff: Bool { totalSaved >= ticketPrice }
}

struct Provider: TimelineProvider {
    func placeholder(in c: Context) -> SavingsEntry {
        SavingsEntry(date: Date(), totalSaved: 240, ticketPrice: 727, visitCount: 6,
                     lastVisitName: "Nordkette", seasonEnd: nil)
    }
    func getSnapshot(in c: Context, completion: @escaping (SavingsEntry) -> Void) { completion(current()) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<SavingsEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .hour, value: 2, to: Date()) ?? Date()
        completion(Timeline(entries: [current()], policy: .after(next)))
    }
    private func current() -> SavingsEntry {
        let s = WidgetBridge.read()
        return SavingsEntry(date: Date(), totalSaved: s.totalSaved, ticketPrice: s.ticketPrice,
                            visitCount: s.visitCount, lastVisitName: s.lastVisitName, seasonEnd: s.seasonEnd)
    }
}

// MARK: - Ring

private struct WidgetRing: View {
    let progress: Double
    let isPaidOff: Bool
    var lineWidth: CGFloat = 11
    var showSegments = true

    var body: some View {
        ZStack {
            if showSegments {
                ForEach(0..<36, id: \.self) { i in
                    let active = Double(i) / 36.0 <= progress
                    Capsule()
                        .fill(active ? Color.white : Color.white.opacity(0.3))
                        .frame(width: 2, height: 6)
                        .offset(y: -52)
                        .rotationEffect(.degrees(Double(i) / 36.0 * 360))
                }
            }
            Circle().stroke(.white.opacity(0.25), lineWidth: lineWidth)
            Circle().trim(from: 0, to: progress)
                .stroke(.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(Int(progress * 100))")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                Text("%").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .foregroundStyle(.white)
        }
    }
}

// MARK: - Small / Medium View

struct FreizeitWidgetEntryView: View {
    var entry: SavingsEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 18) {
                WidgetRing(progress: entry.progress, isPaidOff: entry.isPaidOff)
                    .frame(width: 96, height: 96).padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 6) {
                    Text("FreizeitPass").font(.headline).foregroundStyle(.white)
                    Text("€\(Int(entry.totalSaved)) / €\(Int(entry.ticketPrice))")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.9))
                    if entry.isPaidOff {
                        Label("bezahlt!", systemImage: "checkmark.seal.fill")
                            .font(.caption.bold()).foregroundStyle(.white)
                    } else {
                        Text("noch €\(Int(entry.remaining))").font(.caption).foregroundStyle(.white.opacity(0.85))
                    }
                    Text("\(entry.visitCount) Besuche").font(.caption2).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
            }
            .padding()
            .containerBackground(for: .widget) {
                (entry.isPaidOff ? WColor.successGrad : WColor.heroGrad)
            }
        default:
            VStack(spacing: 8) {
                WidgetRing(progress: entry.progress, isPaidOff: entry.isPaidOff)
                    .frame(width: 84, height: 84)
                Text("€\(Int(entry.totalSaved)) / €\(Int(entry.ticketPrice))")
                    .font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.9))
            }
            .padding()
            .containerBackground(for: .widget) {
                (entry.isPaidOff ? WColor.successGrad : WColor.heroGrad)
            }
        }
    }
}

// MARK: - Large View

struct FreizeitLargeWidgetEntryView: View {
    var entry: SavingsEntry

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("FreizeitPass").font(.headline).foregroundStyle(.white)
                    Text(entry.isPaidOff ? "Ticket bezahlt!" : "Amortisation")
                        .font(.caption).foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                WidgetRing(progress: entry.progress, isPaidOff: entry.isPaidOff, lineWidth: 9)
                    .frame(width: 74, height: 74)
            }

            // Fortschrittsbalken
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25)).frame(height: 12)
                    Capsule().fill(.white).frame(width: geo.size.width * entry.progress, height: 12)
                }
            }
            .frame(height: 12)

            HStack {
                statBlock("Gespart", "€\(Int(entry.totalSaved))")
                Spacer()
                statBlock(entry.isPaidOff ? "Gewinn" : "Offen",
                          "€\(Int(entry.isPaidOff ? entry.totalSaved - entry.ticketPrice : entry.remaining))")
                Spacer()
                statBlock("Besuche", "\(entry.visitCount)")
            }

            if !entry.lastVisitName.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                    Text("Zuletzt: \(entry.lastVisitName)").lineLimit(1)
                    Spacer()
                }
                .font(.caption).foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding()
        .containerBackground(for: .widget) {
            (entry.isPaidOff ? WColor.successGrad : WColor.heroGrad)
        }
    }

    private func statBlock(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(.white)
            Text(label).font(.caption2).foregroundStyle(.white.opacity(0.8))
        }
    }
}

// MARK: - Widget-Definitionen

struct FreizeitWidget: Widget {
    let kind = "FreizeitWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            FreizeitWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("FreizeitPass")
        .description("Dein Amortisations-Fortschritt.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FreizeitLargeWidget: Widget {
    let kind = "FreizeitLargeWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            FreizeitLargeWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("FreizeitPass groß")
        .description("Fortschritt mit Details und letztem Besuch.")
        .supportedFamilies([.systemLarge])
    }
}
