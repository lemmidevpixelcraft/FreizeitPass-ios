//
//  FacilityHeader.swift
//  FreizeitPass
//
//  Umschaltbarer Kopfbereich der Einrichtungs-Detailseite:
//   • Karte (mit Stil-Wahl und Vollbild)
//   • Symbolbild (kategorie-spezifische Grafik)
//   • Eigenes Foto (falls vorhanden)
//
//  Die Auswahl wird pro Einrichtung in UserDefaults gemerkt
//  (kein Datenmodell-Feld -> kein App-Löschen nötig).
//

import SwiftUI
import MapKit
import SwiftData
import PhotosUI

// MARK: - Darstellungsart

enum FacilityHeaderMode: String, CaseIterable, Identifiable {
    case map, symbol, photo
    var id: String { rawValue }

    var labelKey: LocalizedStringKey {
        switch self {
        case .map: return "header_mode_map"
        case .symbol: return "header_mode_symbol"
        case .photo: return "header_mode_photo"
        }
    }
    var icon: String {
        switch self {
        case .map: return "map.fill"
        case .symbol: return "sparkles"
        case .photo: return "photo.fill"
        }
    }
}

// MARK: - Kartenstil

enum FacilityMapStyle: String, CaseIterable, Identifiable {
    case standard, hybrid, satellite
    var id: String { rawValue }

    var labelKey: LocalizedStringKey {
        switch self {
        case .standard: return "map_style_standard"
        case .hybrid: return "map_style_hybrid"
        case .satellite: return "map_style_satellite"
        }
    }
    var mapStyle: MapStyle {
        switch self {
        case .standard: return .standard
        case .hybrid: return .hybrid
        case .satellite: return .imagery
        }
    }
}

// MARK: - Speicherung pro Einrichtung

enum FacilityHeaderPrefs {
    private static func key(_ facility: Facility) -> String {
        let id = facility.seedKey.isEmpty ? facility.name : facility.seedKey
        return "headerMode.\(id)"
    }
    private static func styleKey(_ facility: Facility) -> String {
        let id = facility.seedKey.isEmpty ? facility.name : facility.seedKey
        return "headerMapStyle.\(id)"
    }

    static func mode(for facility: Facility) -> FacilityHeaderMode {
        if let raw = UserDefaults.standard.string(forKey: key(facility)),
           let m = FacilityHeaderMode(rawValue: raw) {
            return m
        }
        return .map
    }
    static func setMode(_ mode: FacilityHeaderMode, for facility: Facility) {
        UserDefaults.standard.set(mode.rawValue, forKey: key(facility))
    }

    static func mapStyle(for facility: Facility) -> FacilityMapStyle {
        if let raw = UserDefaults.standard.string(forKey: styleKey(facility)),
           let s = FacilityMapStyle(rawValue: raw) { return s }
        return .standard
    }
    static func setMapStyle(_ style: FacilityMapStyle, for facility: Facility) {
        UserDefaults.standard.set(style.rawValue, forKey: styleKey(facility))
    }
}

// MARK: - Kopfbereich

struct FacilityHeaderView: View {
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var context
    @EnvironmentObject var settings: AppSettings
    let facility: Facility

    @State private var mode: FacilityHeaderMode = .map
    @State private var mapStyle: FacilityMapStyle = .standard
    @State private var showFullscreenMap = false
    @State private var loaded = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPaywall = false

    private var hasPhoto: Bool { facility.photoData != nil }
    // Foto-Knopf ist immer verfügbar – auch ohne hinterlegtes Bild
    // (dann erscheint ein Auswahlfeld zum Hinzufügen).
    private var availableModes: [FacilityHeaderMode] { FacilityHeaderMode.allCases }

    var body: some View {
        VStack(spacing: 10) {
            // Umschalter
            HStack(spacing: 8) {
                ForEach(availableModes) { m in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { mode = m }
                        FacilityHeaderPrefs.setMode(m, for: facility)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: m.icon).font(.caption)
                            Text(m.labelKey).font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(
                            mode == m ? AnyShapeStyle(Gradients.forCategory(facility.categoryRaw))
                                      : AnyShapeStyle(Color.secondary.opacity(0.12)),
                            in: Capsule())
                        .foregroundStyle(mode == m ? .white : .secondary)
                        .contentShape(Capsule())   // ganze Fläche antippbar
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .zIndex(1)   // Umschalter liegt immer über dem Kopfbereich

            // Inhalt
            Group {
                switch mode {
                case .map:    mapHeader
                case .symbol: symbolHeader
                case .photo:  photoHeader
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .onAppear {
            guard !loaded else { return }
            mode = FacilityHeaderPrefs.mode(for: facility)
            mapStyle = FacilityHeaderPrefs.mapStyle(for: facility)
            loaded = true
        }
        .fullScreenCover(isPresented: $showFullscreenMap) {
            FacilityMapFullscreen(facility: facility, style: $mapStyle)
        }
        .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .photos) }
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                facility.photoData = downscale(data)
                facility.isUserEdited = true      // eigenes Foto bei Updates behalten
                try? context.save()
                pickerItem = nil
            }
        }
    }

    // Bild verkleinern, damit die Datenbank schlank bleibt
    private func downscale(_ data: Data, maxDimension: CGFloat = 1200) -> Data? {
        guard let img = UIImage(data: data) else { return data }
        let size = img.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        if scale >= 1 { return img.jpegData(compressionQuality: 0.8) ?? data }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let r = UIGraphicsImageRenderer(size: newSize)
        return r.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }.jpegData(compressionQuality: 0.8)
    }

    // MARK: Karte

    private var mapHeader: some View {
        ZStack(alignment: .bottomLeading) {
            Map(initialPosition: .region(MKCoordinateRegion(
                center: facility.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)))) {
                Marker(facility.name, coordinate: facility.coordinate)
            }
            .mapStyle(mapStyle.mapStyle)
            .frame(height: 200)
            .allowsHitTesting(false)

            categoryBadge

            // Kartenstil + Vollbild
            VStack(spacing: 8) {
                Menu {
                    ForEach(FacilityMapStyle.allCases) { s in
                        Button {
                            mapStyle = s
                            FacilityHeaderPrefs.setMapStyle(s, for: facility)
                        } label: {
                            Label(s.labelKey, systemImage: mapStyle == s ? "checkmark" : "map")
                        }
                    }
                } label: {
                    headerIconButton("square.3.layers.3d")
                }
                Button { showFullscreenMap = true } label: {
                    headerIconButton("arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
    }

    private func headerIconButton(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(width: 34, height: 34)
            .background(.ultraThinMaterial, in: Circle())
    }

    // MARK: Symbolbild (in SwiftUI gezeichnet)

    private var symbolHeader: some View {
        ZStack(alignment: .bottomLeading) {
            Gradients.forCategory(facility.categoryRaw)

            // Dekorative Formen für etwas Tiefe.
            // Wichtig: rein dekorativ -> dürfen keine Tipps abfangen, sonst
            // blockieren sie (durch den Versatz nach oben) die Umschalt-Chips.
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: geo.size.width * 0.7)
                        .offset(x: geo.size.width * 0.32, y: -geo.size.height * 0.28)
                    Circle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: geo.size.width * 0.45)
                        .offset(x: -geo.size.width * 0.28, y: geo.size.height * 0.34)
                }
            }
            .allowsHitTesting(false)

            Image(systemName: facility.category.symbol)
                .font(.system(size: 68, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)

            categoryBadge
        }
        .frame(height: 200)
        .clipped()   // nichts darf über den Kopfbereich hinausragen
    }

    // MARK: Eigenes Foto

    @ViewBuilder
    private var photoHeader: some View {
        if let data = facility.photoData, let img = UIImage(data: data) {
            ZStack(alignment: .bottomLeading) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(height: 200).frame(maxWidth: .infinity)
                    .clipped()
                categoryBadge

                // Foto wechseln (PhotosPicker direkt, kein isPresented-Modifier)
                HStack(spacing: 8) {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        headerIconButton("photo.on.rectangle")
                    }
                    Button {
                        facility.photoData = nil
                        try? context.save()
                    } label: {
                        headerIconButton("trash")
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        } else if settings.isPro {
            // Kein Foto hinterlegt: direkt eines auswählen
            ZStack {
                Gradients.forCategory(facility.categoryRaw).opacity(0.35)
                VStack(spacing: 12) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 38, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("photo_empty_hint")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Text("add_photo").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18).padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding()
            }
            .frame(height: 200)
        } else {
            // Ohne Pro: Funktion zeigen, aber gesperrt
            ZStack {
                Gradients.forCategory(facility.categoryRaw).opacity(0.35)
                VStack(spacing: 12) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("photo_pro_hint")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        showPaywall = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "crown.fill").font(.caption)
                            Text("trip_unlock_pro").font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 9)
                        .background(Gradients.hero, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding()
            }
            .frame(height: 200)
        }
    }

    private var categoryBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: facility.category.symbol)
            Text(facility.category.rawValue).font(.caption.bold())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Gradients.forCategory(facility.categoryRaw), in: Capsule())
        .padding(12)
    }
}

// MARK: - Vollbild-Karte

struct FacilityMapFullscreen: View {
    @Environment(\.dismiss) private var dismiss
    let facility: Facility
    @Binding var style: FacilityMapStyle

    var body: some View {
        NavigationStack {
            Map(initialPosition: .region(MKCoordinateRegion(
                center: facility.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)))) {
                Marker(facility.name, coordinate: facility.coordinate)
                UserAnnotation()
            }
            .mapStyle(style.mapStyle)
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(facility.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(FacilityMapStyle.allCases) { s in
                            Button {
                                style = s
                                FacilityHeaderPrefs.setMapStyle(s, for: facility)
                            } label: {
                                Label(s.labelKey, systemImage: style == s ? "checkmark" : "map")
                            }
                        }
                    } label: { Image(systemName: "square.3.layers.3d") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("done") { dismiss() }
                }
            }
        }
    }
}
