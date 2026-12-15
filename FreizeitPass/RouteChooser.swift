//
//  RouteChooser.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 04.08.26.
//

//
//  RouteChooser.swift
//  FreizeitPass
//
//  Einheitliche Routen-App-Auswahl als kompaktes Bottom-Sheet.
//  Erscheint immer unten am Bildschirm (nah am „Route dorthin"-Button),
//  statt wie confirmationDialog je nach Kontext oben aufzutauchen.
//

import SwiftUI
import MapKit
import UIKit

struct RouteChooserSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme
    let name: String
    let lat: Double
    let lon: Double

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(.secondary.opacity(0.4)).frame(width: 40, height: 5).padding(.top, 10).padding(.bottom, 16)

            Text("route_choose_app").font(.headline).padding(.bottom, 4)
            Text(name).font(.caption).foregroundStyle(.secondary).lineLimit(1).padding(.bottom, 18)

            VStack(spacing: 10) {
                Button { openApple(); dismiss() } label: {
                    routeRow(icon: "map.fill", title: "route_apple", tint: theme.c2)
                }
                Button { openGoogle(); dismiss() } label: {
                    routeRow(icon: "location.fill", title: "route_google", tint: .green)
                }
            }
            .padding(.horizontal, 16)

            Button("cancel") { dismiss() }
                .font(.subheadline).foregroundStyle(.secondary)
                .padding(.top, 16).padding(.bottom, 8)
        }
        .padding(.bottom, 12)
        .presentationDetents([.height(280)])
        .presentationDragIndicator(.hidden)
    }

    private func routeRow(icon: String, title: LocalizedStringKey, tint: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(.white)
                .frame(width: 44, height: 44).background(tint, in: RoundedRectangle(cornerRadius: 12))
            Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
            Spacer()
            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(theme.c1.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func openApple() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)))
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
    private func openGoogle() {
        if let appURL = URL(string: "comgooglemaps://?daddr=\(lat),\(lon)&directionsmode=driving"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lon)") {
            UIApplication.shared.open(webURL)
        }
    }
}

// Kleiner Helfer: identifizierbare Koordinate für .sheet(item:)
struct RouteTarget: Identifiable {
    let id = UUID()
    let name: String
    let lat: Double
    let lon: Double
}
