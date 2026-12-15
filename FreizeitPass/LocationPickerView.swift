//
//  LocationPickerView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 20.06.26.
//


//
//  LocationPickerView.swift
//  FreizeitPass
//
//  Manuelle Standortwahl: Textsuche (MKLocalSearch) + Karte zum Pin-Feinjustieren.
//  Fallback, wenn das automatische Geocoding eine Adresse nicht findet.
//

import SwiftUI
import MapKit

struct LocationPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme

    let initialName: String
    let onPick: (CLLocationCoordinate2D) -> Void

    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var camera: MapCameraPosition
    @State private var pin: CLLocationCoordinate2D
    @State private var searching = false

    init(initialName: String, start: CLLocationCoordinate2D?, onPick: @escaping (CLLocationCoordinate2D) -> Void) {
        self.initialName = initialName
        self.onPick = onPick
        let center = start ?? CLLocationCoordinate2D(latitude: 47.2682, longitude: 11.3923)
        _pin = State(initialValue: center)
        _camera = State(initialValue: .region(MKCoordinateRegion(
            center: center, span: MKCoordinateSpan(latitudeDelta: 0.15, longitudeDelta: 0.15))))
        _query = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Suchfeld
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("loc_search_placeholder", text: $query)
                        .onSubmit { Task { await search() } }
                    if searching { ProgressView() }
                    Button { Task { await search() } } label: { Text("loc_search_button") }
                        .disabled(query.isEmpty)
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding()

                // Ergebnisliste
                if !results.isEmpty {
                    List(results, id: \.self) { item in
                        Button {
                            if let c = item.placemark.location?.coordinate {
                                setPin(c)
                                results = []
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "—").font(.subheadline.weight(.medium))
                                Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .frame(maxHeight: 200)
                }

                // Karte mit verschiebbarem Pin (Tippen setzt den Pin)
                MapReader { proxy in
                    Map(position: $camera) {
                        Marker("loc_target", coordinate: pin).tint(theme.c2)
                    }
                    .onTapGesture { location in
                        if let c = proxy.convert(location, from: .local) { setPin(c) }
                    }
                }
                .overlay(alignment: .bottom) {
                    Text("loc_tap_hint").font(.caption).padding(8)
                        .background(.ultraThinMaterial, in: Capsule()).padding(.bottom, 8)
                }

                // Speichern
                Button {
                    onPick(pin); dismiss()
                } label: {
                    Text("loc_use_point").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .foregroundStyle(.white).background(theme.hero, in: RoundedRectangle(cornerRadius: 16))
                }
                .padding()
            }
            .navigationTitle("loc_picker_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } } }
            .task { await search() }
        }
    }

    private func setPin(_ c: CLLocationCoordinate2D) {
        pin = c
        camera = .region(MKCoordinateRegion(center: c, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
    }

    private func search() async {
        guard !query.isEmpty else { return }
        searching = true
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query + ", Tirol, Österreich"
        request.region = MKCoordinateRegion(center: pin, span: MKCoordinateSpan(latitudeDelta: 1.5, longitudeDelta: 1.5))
        do {
            let response = try await MKLocalSearch(request: request).start()
            results = Array(response.mapItems.prefix(8))
            if let first = response.mapItems.first?.placemark.location?.coordinate {
                setPin(first)
            }
        } catch {
            results = []
        }
        searching = false
    }
}
