//
//  SplashView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 20.06.26.
//


//
//  SplashView.swift
//  FreizeitPass
//
//  Animierter Start: Ticket-Ring zeichnet sich auf dem Theme-Verlauf,
//  dann sanfter Übergang in die App.
//

import SwiftUI

struct SplashView: View {
    @Environment(\.theme) var theme
    let onFinished: () -> Void

    @State private var ringProgress: CGFloat = 0
    @State private var logoScale: CGFloat = 0.7
    @State private var logoOpacity: CGFloat = 0
    @State private var titleOpacity: CGFloat = 0
    @State private var fadeOut = false

    var body: some View {
        ZStack {
            theme.hero.ignoresSafeArea()

            // dezente Bergsilhouette unten
            GeometryReader { geo in
                Path { p in
                    let w = geo.size.width, h = geo.size.height
                    p.move(to: CGPoint(x: 0, y: h))
                    p.addLine(to: CGPoint(x: w * 0.2, y: h * 0.72))
                    p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.84))
                    p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.66))
                    p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.82))
                    p.addLine(to: CGPoint(x: w, y: h * 0.72))
                    p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
                }.fill(.white.opacity(0.10))
            }
            .ignoresSafeArea()

            VStack(spacing: 22) {
                ZStack {
                    // Segmentierte Ticket-Skala
                    ForEach(0..<44, id: \.self) { i in
                        let active = CGFloat(i) / 44.0 <= ringProgress
                        Capsule()
                            .fill(active ? Color.white : Color.white.opacity(0.25))
                            .frame(width: 3, height: 12)
                            .offset(y: -74)
                            .rotationEffect(.degrees(Double(i) / 44.0 * 360))
                    }
                    Circle().stroke(.white.opacity(0.25), lineWidth: 12)
                        .frame(width: 112, height: 112)
                    Circle().trim(from: 0, to: ringProgress)
                        .stroke(.white, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 112, height: 112)
                    Image(systemName: "mountain.2.fill")
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(.white)
                        .scaleEffect(logoScale)
                        .opacity(logoOpacity)
                }

                VStack(spacing: 4) {
                    Text("FreizeitPass")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("splash_tagline")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
                .opacity(titleOpacity)
            }
        }
        .opacity(fadeOut ? 0 : 1)
        .onAppear { runAnimation() }
    }

    private func runAnimation() {
        withAnimation(.easeOut(duration: 0.5)) {
            logoOpacity = 1; logoScale = 1
        }
        withAnimation(.easeInOut(duration: 1.0).delay(0.2)) {
            ringProgress = 1
        }
        withAnimation(.easeIn(duration: 0.5).delay(0.5)) {
            titleOpacity = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) {
            withAnimation(.easeInOut(duration: 0.45)) { fadeOut = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onFinished() }
        }
    }
}