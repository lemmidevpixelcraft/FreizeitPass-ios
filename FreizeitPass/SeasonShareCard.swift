//
//  SeasonShareCard.swift
//  FreizeitPass
//
//  Teilbare Saison-Karte: Amortisation, Ersparnis und die beliebtesten Ziele.
//
//  Feste Maße, feste Farben, immer heller Text – damit die Karte auf jedem
//  Gerät und in jedem Messenger gleich aussieht.
//

import SwiftUI

// MARK: - Daten für die Karte

struct SeasonShareData: Identifiable {
    var id: String { label + "|" + (profileName ?? "") }
    let label: String              // "2025/26"
    let ticketPrice: Double
    let saved: Double
    let visitCount: Int
    let topPlaces: [(name: String, count: Int, saved: Double)]
    let topCategory: String?
    /// Zeitraum der Saison – gehört zu den Daten, damit ihn niemand
    /// getrennt durchreichen muss (das ging beim Öffnen des Sheets schief).
    let start: Date
    let end: Date
    var profileName: String? = nil

    var isPaidOff: Bool { ticketPrice > 0 && saved >= ticketPrice }
    var percent: Int {
        guard ticketPrice > 0 else { return 0 }
        return min(999, Int((saved / ticketPrice * 100).rounded()))
    }
    var balance: Double { saved - ticketPrice }

    static func build(label: String, ticketPrice: Double,
                      visits: [Visit], from start: Date, to end: Date,
                      profileName: String? = nil) -> SeasonShareData {
        let inRange = visits.filter { visit in
            guard visit.date >= start && visit.date <= end else { return false }
            return profileName.map { visit.includesProfile(named: $0) } ?? true
        }

        var counts: [String: (count: Int, saved: Double)] = [:]
        var categoryCounts: [String: Int] = [:]
        for v in inRange {
            guard let f = v.facility else { continue }
            let current = counts[f.name] ?? (0, 0)
            let saved = profileName.map { v.saved(for: $0) } ?? v.savedAmount
            counts[f.name] = (current.count + 1, current.saved + saved)
            categoryCounts[f.categoryRaw, default: 0] += 1
        }

        var ranked: [(name: String, count: Int, saved: Double)] = []
        for (name, value) in counts {
            ranked.append((name: name, count: value.count, saved: value.saved))
        }
        ranked.sort { a, b in
            if a.count != b.count { return a.count > b.count }
            return a.saved > b.saved
        }
        let top: [(name: String, count: Int, saved: Double)] = Array(ranked.prefix(3))
        let totalSaved = BonusAmounts.total(inRange.map { visit in
            profileName.map { visit.saved(for: $0) } ?? visit.savedAmount
        })

        var bestCategory: String? = nil
        var bestCount = 0
        for (category, count) in categoryCounts where count > bestCount {
            bestCategory = category
            bestCount = count
        }

        return SeasonShareData(label: label, ticketPrice: ticketPrice,
                               saved: totalSaved, visitCount: inRange.count,
                               topPlaces: top, topCategory: bestCategory,
                               start: start, end: end, profileName: profileName)
    }
}

// MARK: - Farbstile mit Motiv

enum SeasonCardStyle: String, CaseIterable, Identifiable {
    case alpine, sunset, winter, forest, ocean, night

    var id: String { rawValue }

    var colors: [Color] {
        switch self {
        case .alpine: return [Color(red: 0.45, green: 0.80, blue: 0.92),
                              Color(red: 0.20, green: 0.52, blue: 0.80),
                              Color(red: 0.22, green: 0.32, blue: 0.55)]
        case .sunset: return [Color(red: 1.00, green: 0.78, blue: 0.36),
                              Color(red: 0.98, green: 0.45, blue: 0.32),
                              Color(red: 0.62, green: 0.20, blue: 0.48)]
        case .winter: return [Color(red: 0.90, green: 0.95, blue: 1.00),
                              Color(red: 0.55, green: 0.72, blue: 0.90),
                              Color(red: 0.24, green: 0.38, blue: 0.62)]
        case .forest: return [Color(red: 0.56, green: 0.85, blue: 0.50),
                              Color(red: 0.16, green: 0.60, blue: 0.40),
                              Color(red: 0.06, green: 0.30, blue: 0.26)]
        case .ocean:  return [Color(red: 0.35, green: 0.90, blue: 0.85),
                              Color(red: 0.10, green: 0.55, blue: 0.75),
                              Color(red: 0.05, green: 0.22, blue: 0.45)]
        case .night:  return [Color(red: 0.36, green: 0.34, blue: 0.70),
                              Color(red: 0.17, green: 0.16, blue: 0.40),
                              Color(red: 0.05, green: 0.05, blue: 0.16)]
        }
    }

    var labelKey: LocalizedStringKey {
        switch self {
        case .alpine: return "cardstyle_alpine"
        case .sunset: return "cardstyle_sunset"
        case .winter: return "cardstyle_winter"
        case .forest: return "cardstyle_forest"
        case .ocean:  return "cardstyle_ocean"
        case .night:  return "cardstyle_night"
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Aufbau der Collage

enum CollageLayout: String, CaseIterable, Identifiable {
    case single, stripes, grid, mosaic

    var id: String { rawValue }

    var labelKey: LocalizedStringKey {
        switch self {
        case .single:  return "collage_single"
        case .stripes: return "collage_stripes"
        case .grid:    return "collage_grid"
        case .mosaic:  return "collage_mosaic"
        }
    }
    var icon: String {
        switch self {
        case .single:  return "square.fill"
        case .stripes: return "rectangle.split.3x1.fill"
        case .grid:    return "square.grid.2x2.fill"
        case .mosaic:  return "rectangle.grid.1x2.fill"
        }
    }
    /// Wie viele Fotos der Aufbau nutzt.
    var photoCount: Int {
        switch self {
        case .single: return 1
        case .stripes: return 3
        case .grid: return 4
        case .mosaic: return 3
        }
    }
}

// MARK: - Die Karte

struct SeasonShareCard: View {
    let data: SeasonShareData
    var style: SeasonCardStyle = .alpine
    var photos: [UIImage] = []
    var layout: CollageLayout = .grid
    /// Wie stark der Farbverlauf über den Fotos liegt (0 = nur Foto).
    var tintStrength: Double = 0.55
    /// true beim Erzeugen des Teilen-Bildes: keine runden Ecken.
    /// Grund: Runde Ecken erzeugen durchsichtige Bildbereiche, die viele
    /// Messenger weiß (oder schwarz) füllen – das sieht nach Fehler aus.
    var forExport: Bool = false

    static let size = CGSize(width: 360, height: 450)

    private var hasPhotos: Bool { !photos.isEmpty }

    var body: some View {
        ZStack {
            background
            content
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: forExport ? 0 : 28, style: .continuous))
    }

    // MARK: Hintergrund

    @ViewBuilder
    private var background: some View {
        if hasPhotos {
            ZStack {
                collage
                style.gradient.opacity(tintStrength)
                // Immer etwas Abdunklung oben/unten, damit Text lesbar bleibt
                LinearGradient(colors: [.black.opacity(0.45), .clear, .black.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .clipped()
        } else {
            ZStack {
                style.gradient
                motif
            }
        }
    }

    /// Dezentes Motiv je Farbstil – macht die Stile unterscheidbar.
    @ViewBuilder
    private var motif: some View {
        switch style {
        case .alpine, .winter:
            MountainShape()
                .fill(.white.opacity(style == .winter ? 0.30 : 0.14))
                .frame(height: 170)
                .frame(maxHeight: .infinity, alignment: .bottom)
        case .sunset:
            ZStack {
                Circle().fill(.white.opacity(0.22)).frame(width: 130)
                    .offset(x: 80, y: -120)
                WaveShape().fill(.white.opacity(0.16))
                    .frame(height: 90).frame(maxHeight: .infinity, alignment: .bottom)
            }
        case .ocean:
            VStack(spacing: 0) {
                Spacer()
                WaveShape().fill(.white.opacity(0.16)).frame(height: 80)
                WaveShape().fill(.white.opacity(0.12)).frame(height: 60)
            }
        case .forest:
            HStack(alignment: .bottom, spacing: 16) {
                ForEach(0..<5, id: \.self) { index in
                    TreeShape().fill(.white.opacity(0.15))
                        .frame(width: 40, height: index % 2 == 0 ? 110 : 80)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        case .night:
            ZStack {
                ForEach(0..<18, id: \.self) { index in
                    Circle().fill(.white.opacity(0.5))
                        .frame(width: index % 3 == 0 ? 3 : 2)
                        .offset(x: CGFloat((index * 53) % 320) - 160,
                                y: CGFloat((index * 97) % 260) - 180)
                }
                MountainShape().fill(.black.opacity(0.25))
                    .frame(height: 150).frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    /// Collage im gewählten Aufbau.
    @ViewBuilder
    private var collage: some View {
        let list = Array(photos.prefix(layout.photoCount))
        switch layout {
        case .single:
            photoView(list.first)
        case .stripes:
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { i in photoView(list[safe: i]) }
            }
        case .grid:
            VStack(spacing: 2) {
                HStack(spacing: 2) { photoView(list[safe: 0]); photoView(list[safe: 1]) }
                HStack(spacing: 2) { photoView(list[safe: 2]); photoView(list[safe: 3]) }
            }
        case .mosaic:
            HStack(spacing: 2) {
                photoView(list[safe: 0]).frame(width: Self.size.width * 0.6)
                VStack(spacing: 2) { photoView(list[safe: 1]); photoView(list[safe: 2]) }
            }
        }
    }

    @ViewBuilder
    private func photoView(_ image: UIImage?) -> some View {
        GeometryReader { geo in
            if let image {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            } else {
                style.colors[1]
            }
        }
    }

    // MARK: Inhalt

    private var content: some View {
        VStack(spacing: 0) {
            header
            ringSection
            statsRow
            if !data.topPlaces.isEmpty { topSection }
            Spacer(minLength: 0)
            footer
        }
        .padding(22)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text("share_season_title")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .textCase(.uppercase).tracking(1.2)
                Text(data.label)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if let profileName = data.profileName {
                    Text(verbatim: profileName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: data.isPaidOff ? "checkmark.seal.fill" : "figure.hiking")
                .font(.system(size: 22))
                .foregroundStyle(.white.opacity(0.9))
        }
        .shadow(color: .black.opacity(hasPhotos ? 0.4 : 0), radius: 4, y: 1)
    }

    private var ringSection: some View {
        ZStack {
            if data.ticketPrice > 0 {
                Circle().stroke(.white.opacity(0.25), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: min(1, Double(data.percent) / 100))
                    .stroke(.white, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(data.percent)")
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("%").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            } else {
                Circle().stroke(.white.opacity(0.25), lineWidth: 14)
                VStack(spacing: 0) {
                    Text(euro(data.saved))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text("share_saved").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 18)
            }
        }
        .frame(width: 140, height: 140)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .shadow(color: .black.opacity(hasPhotos ? 0.35 : 0), radius: 6, y: 2)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(value: euro(data.saved), label: "share_saved")
            divider
            stat(value: "\(data.visitCount)", label: "share_visits")
            divider
            if data.ticketPrice > 0 {
                stat(value: data.isPaidOff ? "+\(euro(data.balance))" : euro(max(0, -data.balance)),
                     label: data.isPaidOff ? "share_profit" : "share_open")
            } else if let category = data.topCategory {
                stat(value: "", label: LocalizedStringKey(category))
            } else {
                stat(value: "\(data.topPlaces.count)", label: "share_top_places")
            }
        }
        .padding(.vertical, 12)
        .background(.black.opacity(hasPhotos ? 0.28 : 0.0), in: RoundedRectangle(cornerRadius: 16))
        .background(.white.opacity(hasPhotos ? 0.10 : 0.16), in: RoundedRectangle(cornerRadius: 16))
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.3)).frame(width: 1, height: 26)
    }

    private func stat(value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
    }

    private var topSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("share_top_places")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .textCase(.uppercase).tracking(1.1)
                .padding(.top, 14)

            ForEach(Array(data.topPlaces.enumerated()), id: \.offset) { index, place in
                HStack(spacing: 8) {
                    Text("\(index + 1)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 18, height: 18)
                        .background(.white.opacity(0.22), in: Circle())
                    Text(place.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(place.count)×")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .shadow(color: .black.opacity(hasPhotos ? 0.4 : 0), radius: 3, y: 1)
    }

    private var footer: some View {
        HStack(spacing: 5) {
            Image(systemName: "ticket.fill").font(.system(size: 10))
            Text("share_footer").font(.system(size: 10, weight: .medium))
            Spacer()
            if let cat = data.topCategory {
                Text(LocalizedStringKey(cat)).font(.system(size: 10))
            }
        }
        .foregroundStyle(.white.opacity(0.8))
        .padding(.top, 12)
        .shadow(color: .black.opacity(hasPhotos ? 0.4 : 0), radius: 3, y: 1)
    }

    private func euro(_ value: Double) -> String { "€" + String(Int(value.rounded())) }
}

// MARK: - Motiv-Formen

private struct MountainShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.width * 0.18, y: rect.height * 0.45))
        p.addLine(to: CGPoint(x: rect.width * 0.34, y: rect.height * 0.72))
        p.addLine(to: CGPoint(x: rect.width * 0.52, y: rect.height * 0.12))
        p.addLine(to: CGPoint(x: rect.width * 0.72, y: rect.height * 0.62))
        p.addLine(to: CGPoint(x: rect.width * 0.86, y: rect.height * 0.35))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct WaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.midY))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                   control1: CGPoint(x: rect.width * 0.3, y: 0),
                   control2: CGPoint(x: rect.width * 0.7, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct TreeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: 0))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.55))
        p.addLine(to: CGPoint(x: rect.width * 0.68, y: rect.height * 0.55))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.width * 0.32, y: rect.height * 0.55))
        p.addLine(to: CGPoint(x: 0, y: rect.height * 0.55))
        p.closeSubpath()
        return p
    }
}

// MARK: - Hilfsmittel

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Als Bild rendern

enum SeasonShareRenderer {
    @MainActor
    static func makeImage(for data: SeasonShareData,
                          style: SeasonCardStyle = .alpine,
                          photos: [UIImage] = [],
                          layout: CollageLayout = .grid,
                          tintStrength: Double = 0.55) -> UIImage? {
        let card = SeasonShareCard(data: data, style: style, photos: photos,
                                   layout: layout, tintStrength: tintStrength,
                                   forExport: true)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        // Undurchsichtig: sonst bleiben die Ecken transparent und erscheinen
        // beim Empfänger je nach App weiß oder schwarz.
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
