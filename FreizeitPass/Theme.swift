//
//  Theme.swift
//  FreizeitPass
//
//  Theme-System: 8 wählbare Themes (Saison + Stimmung).
//  Das aktive Theme kommt aus AppSettings.themeId und wird über
//  ThemeProvider in die Views gereicht.
//

import SwiftUI

// MARK: - Theme-Definition

struct AppTheme: Identifiable, Equatable {
    let id: String
    let name: LocalizedStringKey
    let emoji: String
    let c1: Color   // primär
    let c2: Color   // sekundär
    let c3: Color   // akzent
    let success: Color
    let warn: Color

    var hero: LinearGradient {
        LinearGradient(colors: [c1, c2, c3, c2], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var heroRich: LinearGradient {
        LinearGradient(stops: [
            .init(color: c1, location: 0.0),
            .init(color: c2, location: 0.45),
            .init(color: c3, location: 0.8),
            .init(color: c3.opacity(0.9), location: 1.0)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var sunset: LinearGradient {
        LinearGradient(colors: [c3, warn], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var successGrad: LinearGradient {
        LinearGradient(colors: [success, c1], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var ring: AngularGradient {
        AngularGradient(colors: [c1, c2, c3, c2, c1], center: .center,
                        startAngle: .degrees(-90), endAngle: .degrees(270))
    }
    var ringSuccess: AngularGradient {
        AngularGradient(colors: [success, c1, success], center: .center,
                        startAngle: .degrees(-90), endAngle: .degrees(270))
    }
    func tile2(_ a: Color, _ b: Color) -> LinearGradient {
        LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum Themes {
    static let all: [AppTheme] = [
        AppTheme(id: "alpine", name: "theme_alpine", emoji: "🏔️",
                 c1: .init(red: 0.07, green: 0.80, blue: 0.83),
                 c2: .init(red: 0.16, green: 0.50, blue: 0.95),
                 c3: .init(red: 0.36, green: 0.34, blue: 0.93),
                 success: .init(red: 0.20, green: 0.82, blue: 0.51),
                 warn: .init(red: 1.00, green: 0.58, blue: 0.20)),
        AppTheme(id: "summer", name: "theme_summer", emoji: "☀️",
                 c1: .init(red: 1.00, green: 0.78, blue: 0.20),
                 c2: .init(red: 1.00, green: 0.52, blue: 0.21),
                 c3: .init(red: 0.96, green: 0.34, blue: 0.42),
                 success: .init(red: 0.36, green: 0.80, blue: 0.36),
                 warn: .init(red: 0.93, green: 0.27, blue: 0.36)),
        AppTheme(id: "winter", name: "theme_winter", emoji: "❄️",
                 c1: .init(red: 0.45, green: 0.78, blue: 0.95),
                 c2: .init(red: 0.30, green: 0.55, blue: 0.85),
                 c3: .init(red: 0.55, green: 0.62, blue: 0.90),
                 success: .init(red: 0.30, green: 0.80, blue: 0.70),
                 warn: .init(red: 0.95, green: 0.55, blue: 0.45)),
        AppTheme(id: "sunset", name: "theme_sunset", emoji: "🌅",
                 c1: .init(red: 0.98, green: 0.45, blue: 0.40),
                 c2: .init(red: 0.85, green: 0.30, blue: 0.55),
                 c3: .init(red: 0.55, green: 0.28, blue: 0.70),
                 success: .init(red: 0.36, green: 0.78, blue: 0.55),
                 warn: .init(red: 1.00, green: 0.62, blue: 0.20)),
        AppTheme(id: "glacier", name: "theme_glacier", emoji: "🧊",
                 c1: .init(red: 0.60, green: 0.92, blue: 0.93),
                 c2: .init(red: 0.30, green: 0.72, blue: 0.82),
                 c3: .init(red: 0.20, green: 0.52, blue: 0.70),
                 success: .init(red: 0.30, green: 0.82, blue: 0.62),
                 warn: .init(red: 0.95, green: 0.60, blue: 0.35)),
        AppTheme(id: "ocean", name: "theme_ocean", emoji: "🌊",
                 c1: .init(red: 0.10, green: 0.65, blue: 0.78),
                 c2: .init(red: 0.06, green: 0.42, blue: 0.70),
                 c3: .init(red: 0.10, green: 0.25, blue: 0.55),
                 success: .init(red: 0.20, green: 0.82, blue: 0.62),
                 warn: .init(red: 0.96, green: 0.62, blue: 0.25)),
        AppTheme(id: "forest", name: "theme_forest", emoji: "🌲",
                 c1: .init(red: 0.30, green: 0.75, blue: 0.50),
                 c2: .init(red: 0.16, green: 0.55, blue: 0.40),
                 c3: .init(red: 0.10, green: 0.38, blue: 0.30),
                 success: .init(red: 0.45, green: 0.82, blue: 0.40),
                 warn: .init(red: 0.90, green: 0.65, blue: 0.25)),
        AppTheme(id: "midnight", name: "theme_midnight", emoji: "🌌",
                 c1: .init(red: 0.45, green: 0.40, blue: 0.95),
                 c2: .init(red: 0.30, green: 0.25, blue: 0.70),
                 c3: .init(red: 0.55, green: 0.30, blue: 0.80),
                 success: .init(red: 0.30, green: 0.80, blue: 0.70),
                 warn: .init(red: 0.95, green: 0.45, blue: 0.55)),
    ]

    static func theme(id: String) -> AppTheme {
        all.first { $0.id == id } ?? all[0]
    }
}

// MARK: - Environment-Verteilung

private struct ThemeKey: EnvironmentKey {
    static let defaultValue: AppTheme = Themes.all[0]
}
extension EnvironmentValues {
    var theme: AppTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

// Reicht das aktuelle Theme aus AppSettings in den View-Baum
struct ThemeProvider<Content: View>: View {
    @EnvironmentObject var settings: AppSettings
    @ViewBuilder let content: () -> Content
    var body: some View {
        let t = Themes.theme(id: settings.themeId)
        // Statische Fassade aktuell halten (für bestehende Views)
        ThemeRuntime.active = t
        Palette.apply(t)
        return content()
            .environment(\.theme, t)
            .tint(t.c2)
            .id(t.id)   // erzwingt Redraw bei Theme-Wechsel
    }
}

// MARK: - Kategorie-Farben (themen-unabhängig, aber harmonisch)

enum CategoryColor {
    static func color(_ raw: String, theme: AppTheme) -> Color {
        switch raw {
        case "Bergbahn":        return theme.c2
        case "Schwimmbad":      return theme.c1
        case "Eislaufen":       return theme.c3
        case "Museum / Kultur": return theme.success
        //case "Sauna":           return theme.warn
        default:                return theme.c3
        }
    }
}

// MARK: - Bausteine (jetzt theme-bewusst)

struct GlassCard: ViewModifier {
    var corner: CGFloat = 22
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.08), radius: 14, x: 0, y: 6)
    }
}
extension View {
    func glassCard(corner: CGFloat = 22) -> some View { modifier(GlassCard(corner: corner)) }
}

struct GradientHeader: View {
    let gradient: LinearGradient
    var body: some View {
        gradient
            .overlay(LinearGradient(colors: [.black.opacity(0.12), .clear, .black.opacity(0.08)],
                                    startPoint: .top, endPoint: .bottom))
            .overlay(
            GeometryReader { geo in
                Path { p in
                    let w = geo.size.width, h = geo.size.height
                    p.move(to: CGPoint(x: 0, y: h))
                    p.addLine(to: CGPoint(x: w * 0.25, y: h * 0.45))
                    p.addLine(to: CGPoint(x: w * 0.45, y: h * 0.7))
                    p.addLine(to: CGPoint(x: w * 0.65, y: h * 0.3))
                    p.addLine(to: CGPoint(x: w * 0.85, y: h * 0.65))
                    p.addLine(to: CGPoint(x: w, y: h * 0.4))
                    p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
                }.fill(.white.opacity(0.07))
            })
    }
}

struct AppBackground: View {
    @Environment(\.theme) var theme
    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.c1.opacity(0.14), Color(.systemBackground), theme.c3.opacity(0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(theme.c1.opacity(0.18)).frame(width: 280, height: 280).blur(radius: 90)
                .offset(x: -120, y: -260)
            Circle().fill(theme.c3.opacity(0.16)).frame(width: 260, height: 260).blur(radius: 90)
                .offset(x: 140, y: 320)
        }
        .ignoresSafeArea()
    }
}

struct SectionTitle: View {
    @Environment(\.theme) var theme
    let text: LocalizedStringKey
    var color: Color? = nil
    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(color ?? theme.c2).frame(width: 4, height: 18)
            Text(text).font(.headline); Spacer()
        }
    }
}

// MARK: - Statische Fassade (Kompatibilität mit bestehenden Views)
//
// Damit die bestehenden Views (DashboardView, DashboardDetails, StatsView,
// FacilityDetailView, WeatherViews aus dem v3-Update) UNVERÄNDERT weiterlaufen,
// spiegeln Palette/Gradients das aktive Theme. ThemeProvider aktualisiert sie.
// Hinweis: globaler Zustand – für eine App mit einem aktiven Theme völlig ok.

enum Palette {
    static var teal = Themes.all[0].c1
    static var blue = Themes.all[0].c2
    static var indigo = Themes.all[0].c3
    static var violet = Themes.all[0].c3
    static var pink = Themes.all[0].warn
    static var orange = Themes.all[0].warn
    static var green = Themes.all[0].success
    static var sunny = Color(red: 1.0, green: 0.80, blue: 0.25)

    static func category(_ raw: String) -> Color {
        CategoryColor.color(raw, theme: ThemeRuntime.active)
    }

    static func apply(_ t: AppTheme) {
        teal = t.c1; blue = t.c2; indigo = t.c3; violet = t.c3
        pink = t.warn; orange = t.warn; green = t.success
    }
}

enum Gradients {
    static var hero: LinearGradient { ThemeRuntime.active.hero }
    static var sunset: LinearGradient { ThemeRuntime.active.sunset }
    static var success: LinearGradient { ThemeRuntime.active.successGrad }
    static var ring: AngularGradient { ThemeRuntime.active.ring }
    static var ringSuccess: AngularGradient { ThemeRuntime.active.ringSuccess }
    static func forCategory(_ raw: String) -> LinearGradient {
        let c = CategoryColor.color(raw, theme: ThemeRuntime.active)
        return LinearGradient(colors: [c, c.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum ThemeRuntime {
    static var active: AppTheme = Themes.all[0]
}

// MARK: - Wetter-Glyphen (unverändert)

enum WeatherGlyph {
    static func symbol(for code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67: return "cloud.rain.fill"
        case 71, 73, 75, 77: return "cloud.snow.fill"
        case 80, 81, 82: return "cloud.heavyrain.fill"
        case 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }
    static func color(for code: Int) -> Color {
        switch code {
        case 0, 1: return .init(red: 1.0, green: 0.80, blue: 0.25)
        case 2, 3, 45, 48: return .gray
        case 51...67, 80...82: return .init(red: 0.16, green: 0.50, blue: 0.95)
        case 71...77, 85, 86: return .init(red: 0.45, green: 0.80, blue: 0.92)
        case 95...99: return .init(red: 0.58, green: 0.30, blue: 0.95)
        default: return .gray
        }
    }
    static func label(for code: Int) -> String {
        switch code {
        case 0: return NSLocalizedString("wx_clear", comment: "")
        case 1, 2: return NSLocalizedString("wx_partly", comment: "")
        case 3: return NSLocalizedString("wx_cloudy", comment: "")
        case 45, 48: return NSLocalizedString("wx_fog", comment: "")
        case 51...57: return NSLocalizedString("wx_drizzle", comment: "")
        case 61...67, 80...82: return NSLocalizedString("wx_rain", comment: "")
        case 71...77, 85, 86: return NSLocalizedString("wx_snow", comment: "")
        case 95...99: return NSLocalizedString("wx_storm", comment: "")
        default: return ""
        }
    }
}

// Color aus Hex-String (z.B. "#3B82F6")
extension Color {
    init?(hex: String) {
        var hexString = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if hexString.hasPrefix("#") { hexString.removeFirst() }
        guard hexString.count == 6, let rgb = UInt64(hexString, radix: 16) else { return nil }
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
