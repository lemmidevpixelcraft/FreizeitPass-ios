//
//  SeasonSwitch.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 07.07.26.
//


//
//  SeasonSwitch.swift
//  FreizeitPass
//
//  Großer animierter Saison-Schalter: Ganzjahr / Sommer (Sonne) / Winter (Schnee)
//  mit gleitendem Thumb und weichem Farb-/Icon-Übergang.
//

import SwiftUI

struct SeasonSwitch: View {
    @Binding var selection: String   // "all" | "summer" | "winter"
    @Environment(\.theme) var theme

    private let options: [(id: String, icon: String)] = [
        ("all", "circle.hexagongrid.fill"),
        ("summer", "sun.max.fill"),
        ("winter", "snowflake")
    ]

    private var index: Int { options.firstIndex { $0.id == selection } ?? 0 }

    // Hintergrund je Auswahl
    private var bgGradient: LinearGradient {
        switch selection {
        case "summer":
            return LinearGradient(colors: [Color(red: 1.0, green: 0.78, blue: 0.35),
                                           Color(red: 0.98, green: 0.55, blue: 0.25)],
                                  startPoint: .leading, endPoint: .trailing)
        case "winter":
            return LinearGradient(colors: [Color(red: 0.55, green: 0.78, blue: 0.98),
                                           Color(red: 0.35, green: 0.55, blue: 0.9)],
                                  startPoint: .leading, endPoint: .trailing)
        default:
            return LinearGradient(colors: [theme.c1, theme.c2],
                                  startPoint: .leading, endPoint: .trailing)
        }
    }

    private let itemW: CGFloat = 40
    private let itemH: CGFloat = 34

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                ZStack {
                    Image(systemName: opt.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(index == i ? .white : Color.secondary)
                        .scaleEffect(index == i ? 1.15 : 1.0)
                }
                .frame(width: itemW, height: itemH)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                        selection = opt.id
                    }
                }
            }
        }
        .background(
            // gleitender Thumb
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(bgGradient)
                .frame(width: itemW, height: itemH)
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                .offset(x: thumbOffset)
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: selection),
            alignment: .leading
        )
        .padding(3)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(.white.opacity(0.15), lineWidth: 1)
        )
    }

    private var thumbOffset: CGFloat {
        CGFloat(index) * itemW
    }
}