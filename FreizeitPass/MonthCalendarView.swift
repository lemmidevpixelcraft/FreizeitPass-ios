//
//  MonthCalendarView.swift
//  FreizeitPass
//
//  Klassische Monatsübersicht mit Punkten an Tagen, an denen Ausflüge sind
//  (geplant + historisch). Tag antippen -> Auswahl; die Detail-Liste zeigt der
//  Aufrufer darunter an.
//

import SwiftUI

struct MonthCalendarView: View {
    @Environment(\.theme) var theme
    let trips: [Trip]
    var visits: [Visit] = []
    @Binding var selectedDate: Date?
    @State private var month: Date = Date()

    private let cal = Calendar.current
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    // Kategorien pro Tag (für die farbigen Punkte) – aus geplanten Trips UND Besuchen
    private var categoriesByDay: [Date: [String]] {
        var result: [Date: [String]] = [:]
        for t in trips {
            let key = cal.startOfDay(for: t.date)
            result[key, default: []].append(t.categoryRaw)
        }
        for v in visits {
            let key = cal.startOfDay(for: v.date)
            result[key, default: []].append(v.facility?.categoryRaw ?? "")
        }
        return result
    }

    private var monthStart: Date {
        cal.date(from: cal.dateComponents([.year, .month], from: month)) ?? month
    }
    private var daysInMonth: Int {
        cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
    }
    // Wochentag-Offset (Montag als erster Tag)
    private var leadingBlanks: Int {
        let weekday = cal.component(.weekday, from: monthStart) // 1=So ... 7=Sa
        return (weekday + 5) % 7
    }

    // Zell-Liste: führende Leerzellen (0) + Tage 1..n
    private var gridCells: [Int] {
        Array(repeating: 0, count: leadingBlanks) + Array(1...daysInMonth)
    }

    var body: some View {
        VStack(spacing: 12) {
            // Kopf: Monat blättern
            HStack {
                Button { changeMonth(-1) } label: {
                    Image(systemName: "chevron.left").font(.headline).foregroundStyle(theme.c2)
                }
                Spacer()
                Text(monthTitle).font(.headline)
                Spacer()
                Button { changeMonth(1) } label: {
                    Image(systemName: "chevron.right").font(.headline).foregroundStyle(theme.c2)
                }
            }

            // Wochentags-Kopf
            HStack(spacing: 4) {
                ForEach(weekdaySymbols, id: \.self) { s in
                    Text(s).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            // Tagesraster – eine einzige Zell-Liste (Leerzellen = 0), eindeutige IDs
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(Array(gridCells.enumerated()), id: \.offset) { _, day in
                    if day == 0 {
                        Color.clear.frame(height: 38)
                    } else {
                        dayCell(day)
                    }
                }
            }
        }
        .padding()
        .glassCard()
    }

    private func dayCell(_ day: Int) -> some View {
        let date = cal.date(byAdding: .day, value: day - 1, to: monthStart)!
        let dayStart = cal.startOfDay(for: date)
        let dayCats = categoriesByDay[dayStart] ?? []
        let isToday = cal.isDateInToday(date)
        let isSelected = selectedDate.map { cal.isDate($0, inSameDayAs: date) } ?? false

        return Button {
            selectedDate = (isSelected ? nil : date)
        } label: {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(.callout)
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(isSelected ? .white : (isToday ? theme.c2 : .primary))
                // Punkte (max 3) für Einträge an diesem Tag
                HStack(spacing: 2) {
                    ForEach(Array(dayCats.prefix(3).enumerated()), id: \.offset) { _, cat in
                        Circle()
                            .fill(isSelected ? Color.white : CategoryColor.color(cat, theme: theme))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 9).fill(theme.heroRich)
                    } else if isToday {
                        RoundedRectangle(cornerRadius: 9).fill(theme.c1.opacity(0.14))
                    }
                }
            )
        }
        .buttonStyle(.plain)
    }

    private func changeMonth(_ delta: Int) {
        if let m = cal.date(byAdding: .month, value: delta, to: month) {
            withAnimation(.easeInOut(duration: 0.2)) { month = m }
        }
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.locale = .current
        f.dateFormat = "LLLL yyyy"
        return f.string(from: month).capitalized
    }

    private var weekdaySymbols: [String] {
        // Montag-zuerst, kurze Symbole in aktueller Sprache
        let f = DateFormatter()
        f.locale = .current
        let base = f.veryShortStandaloneWeekdaySymbols ?? ["S","M","T","W","T","F","S"]
        // base[0] = Sonntag -> auf Montag-zuerst umordnen
        return Array(base[1...] + base[0...0])
    }
}
