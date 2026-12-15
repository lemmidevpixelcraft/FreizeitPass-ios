//
//  SeasonCardStudio.swift
//  FreizeitPass
//
//  Seite zum Gestalten der Saison-Karte: Farbstil, Aufbau der Collage,
//  Farbstärke und Auswahl der Fotos.
//
//  Die Fotos werden hier SELBST geladen (nicht von außen übergeben). Beim
//  Übergeben war die Liste beim ersten Öffnen leer, weil SwiftUI die Ansicht
//  im selben Durchlauf erzeugt, in dem die Fotos erst gesetzt werden – der
//  Studio hätte dann dauerhaft „keine Fotos" angezeigt.
//

import SwiftUI
import SwiftData
import Photos

struct SeasonCardStudioView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Query private var allVisits: [Visit]

    let data: SeasonShareData

    @State private var style: SeasonCardStyle = .alpine
    @State private var useCollage = false
    @State private var layout: CollageLayout = .grid
    @State private var tint: Double = 0.55

    /// Alle Besuche der Saison, die ein Foto haben (neueste zuerst).
    @State private var photoVisits: [Visit] = []
    /// Ausgewählte Fotos in der Reihenfolge, in der sie erscheinen sollen.
    @State private var selected: [PersistentIdentifier] = []
    /// Zwischenspeicher der verkleinerten Bilder.
    @State private var thumbs: [PersistentIdentifier: UIImage] = [:]
    @State private var loading = true

    @State private var shareImage: UIImage?
    @State private var showPaywall = false
    @State private var showPhotoPicker = false
    @State private var saveMessage: LocalizedStringKey?
    @State private var showSaveInfo = false

    private var photosForCard: [UIImage] {
        guard useCollage, settings.isPro else { return [] }
        return selected.prefix(layout.photoCount).compactMap { thumbs[$0] }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                SeasonShareCard(data: data, style: style, photos: photosForCard,
                                layout: layout, tintStrength: tint)
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                    .padding(.top, 8)

                stylePicker
                collageSection
                if useCollage && settings.isPro && !photoVisits.isEmpty {
                    layoutSection
                    photoSection
                    tintSection
                }
                shareButton
            }
            .padding()
        }
        .navigationTitle("cardstudio_title")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .photos) }
        .sheet(isPresented: $showPhotoPicker) { photoChooser }
        .alert("cardstudio_save_title", isPresented: $showSaveInfo) {
            Button("ok") {}
        } message: { if let saveMessage { Text(saveMessage) } }
        .task { await loadPhotos() }
        .task(id: renderKey) { await renderImage() }
    }

    private var renderKey: String {
        "\(style.rawValue)-\(layout.rawValue)-\(Int(tint * 100))-\(photosForCard.count)-\(selected.map(\.hashValue).description)"
    }

    // MARK: Fotos laden

    private func loadPhotos() async {
        let inSeason = allVisits
            .filter { visit in
                guard visit.date >= data.start && visit.date <= data.end && visit.photoData != nil else { return false }
                return data.profileName.map { visit.includesProfile(named: $0) } ?? true
            }
            .sorted { $0.date > $1.date }

        var images: [PersistentIdentifier: UIImage] = [:]
        for visit in inSeason {
            guard let data = visit.photoData, let image = UIImage(data: data) else { continue }
            images[visit.persistentModelID] = SeasonPhotos.downscale(image)
        }

        await MainActor.run {
            photoVisits = inSeason
            thumbs = images
            // Voreinstellung: die neuesten Fotos
            selected = Array(inSeason.prefix(CollageLayout.grid.photoCount))
                .map(\.persistentModelID)
            loading = false
        }
    }

    // MARK: Farbwahl

    private var stylePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("cardstudio_style").font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(SeasonCardStyle.allCases) { option in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { style = option }
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(option.gradient)
                                    .frame(width: 58, height: 58)
                                    .overlay(miniMotif(option))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(.white, lineWidth: style == option ? 3 : 0))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
                                    .shadow(color: .black.opacity(style == option ? 0.2 : 0),
                                            radius: 5, y: 2)
                                Text(option.labelKey)
                                    .font(.caption2)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .foregroundStyle(style == option ? .primary : .secondary)
                            }
                            // Feste Breite: sonst zerren unterschiedlich lange
                            // Namen wie „Sonnenuntergang" die Abstände auseinander
                            .frame(width: 76)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func miniMotif(_ option: SeasonCardStyle) -> some View {
        switch option {
        case .alpine, .winter, .night:
            Image(systemName: "mountain.2.fill")
                .font(.system(size: 18))
                .foregroundStyle(.white.opacity(option == .winter ? 0.85 : 0.5))
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
        case .sunset:
            Image(systemName: "sun.haze.fill")
                .font(.system(size: 18)).foregroundStyle(.white.opacity(0.6))
        case .ocean:
            Image(systemName: "water.waves")
                .font(.system(size: 18)).foregroundStyle(.white.opacity(0.65))
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 10)
        case .forest:
            Image(systemName: "tree.fill")
                .font(.system(size: 18)).foregroundStyle(.white.opacity(0.5))
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
        }
    }

    // MARK: Collage an/aus

    @ViewBuilder
    private var collageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("cardstudio_collage").font(.subheadline.weight(.semibold))
                if !settings.isPro {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if settings.isPro {
                    Toggle("", isOn: $useCollage).labelsHidden()
                        .disabled(photoVisits.isEmpty)
                }
            }

            if !settings.isPro {
                Button { showPaywall = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "crown.fill").font(.caption)
                        Text("trip_unlock_pro").font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                Text("cardstudio_collage_pro").font(.caption).foregroundStyle(.secondary)
            } else if loading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("cardstudio_loading_photos").font(.caption).foregroundStyle(.secondary)
                }
            } else if photoVisits.isEmpty {
                // Erklärt, woher die Fotos kommen – sonst bleibt unklar, was zu tun ist
                Text("cardstudio_no_photos").font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(String(format: NSLocalizedString("cardstudio_photos_found %d", comment: ""),
                            photoVisits.count))
                    .font(.caption).foregroundStyle(.secondary)
            }

            if settings.isPro {
                Text("cardstudio_photo_source").font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding().glassCard(corner: 16)
    }

    // MARK: Aufbau

    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("cardstudio_layout").font(.subheadline.weight(.semibold))
            HStack(spacing: 10) {
                ForEach(CollageLayout.allCases) { option in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { layout = option }
                        ensureSelectionCount()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: option.icon)
                                .font(.title3)
                                .foregroundStyle(layout == option ? .white : .secondary)
                                .frame(width: 54, height: 46)
                                .background(layout == option
                                            ? AnyShapeStyle(theme.heroRich)
                                            : AnyShapeStyle(Color.secondary.opacity(0.12)),
                                            in: RoundedRectangle(cornerRadius: 11))
                            Text(option.labelKey).font(.caption2)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(layout == option ? .primary : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding().glassCard(corner: 16)
    }

    // MARK: Fotoauswahl

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("cardstudio_photos").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(min(selected.count, layout.photoCount))/\(layout.photoCount)")
                    .font(.caption).foregroundStyle(.secondary)
            }

            // Vorschau der aktuellen Auswahl
            HStack(spacing: 8) {
                ForEach(Array(selected.prefix(layout.photoCount).enumerated()), id: \.offset) { _, id in
                    if let image = thumbs[id] {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Button { shufflePhotos() } label: {
                    Label("cardstudio_shuffle", systemImage: "shuffle")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(theme.c1.opacity(0.15), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button { showPhotoPicker = true } label: {
                    Label("cardstudio_choose", systemImage: "square.grid.2x2")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(theme.c1.opacity(0.15), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding().glassCard(corner: 16)
    }

    /// Eigene Auswahl aus allen Saisonfotos.
    private var photoChooser: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
                    ForEach(photoVisits, id: \.persistentModelID) { visit in
                        let id = visit.persistentModelID
                        let position = selected.firstIndex(of: id)
                        Button { toggle(id) } label: {
                            ZStack(alignment: .topTrailing) {
                                if let image = thumbs[id] {
                                    Image(uiImage: image).resizable().scaledToFill()
                                        .frame(width: 88, height: 88)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                if let position {
                                    Text("\(position + 1)")
                                        .font(.caption2.bold()).foregroundStyle(.white)
                                        .frame(width: 20, height: 20)
                                        .background(theme.c2, in: Circle())
                                        .padding(5)
                                }
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(position != nil ? theme.c2 : .clear, lineWidth: 3))
                            .contentShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("cardstudio_choose")
            .navigationBarTitleDisplayMode(.inline)
            .background(AppBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("cardstudio_shuffle") { shufflePhotos() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("done") { showPhotoPicker = false }
                }
            }
        }
    }

    private func toggle(_ id: PersistentIdentifier) {
        if let index = selected.firstIndex(of: id) {
            selected.remove(at: index)
        } else {
            // Ist das Kontingent voll, rückt das älteste heraus
            if selected.count >= layout.photoCount { selected.removeFirst() }
            selected.append(id)
        }
    }

    private func shufflePhotos() {
        selected = photoVisits.map(\.persistentModelID)
            .shuffled()
            .prefix(layout.photoCount)
            .map { $0 }
    }

    /// Nach einem Wechsel des Aufbaus die Auswahl auffüllen oder kürzen.
    private func ensureSelectionCount() {
        let needed = layout.photoCount
        if selected.count > needed {
            selected = Array(selected.prefix(needed))
        } else if selected.count < needed {
            let missing = photoVisits.map(\.persistentModelID)
                .filter { !selected.contains($0) }
                .prefix(needed - selected.count)
            selected.append(contentsOf: missing)
        }
    }

    // MARK: Farbstärke

    private var tintSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("cardstudio_tint").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(tint * 100)) %").font(.caption).foregroundStyle(.secondary)
            }
            Slider(value: $tint, in: 0...0.85)
            Text("cardstudio_tint_hint").font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding().glassCard(corner: 16)
    }

    // MARK: Teilen

    private func renderImage() async {
        shareImage = nil
        try? await Task.sleep(nanoseconds: 150_000_000)
        shareImage = SeasonShareRenderer.makeImage(for: data, style: style,
                                                   photos: photosForCard,
                                                   layout: layout, tintStrength: tint)
    }

    @ViewBuilder
    private var shareButton: some View {
        if let image = shareImage {
            VStack(spacing: 10) {
                ShareLink(item: Image(uiImage: image),
                          preview: SharePreview("share_season_title", image: Image(uiImage: image))) {
                    Label("share", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .foregroundStyle(.white)
                        .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 16))
                }
                Button { saveToPhotos(image) } label: {
                    Label("cardstudio_save", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(theme.c1.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                        .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 8) {
                ProgressView()
                Text("cardstudio_preparing").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14)
        }
    }
}

// MARK: - In die Fotos-App sichern

extension SeasonCardStudioView {
    /// Legt das Bild in der Fotomediathek ab.
    /// Braucht `NSPhotoLibraryAddUsageDescription` in der Info.plist.
    func saveToPhotos(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    saveMessage = "cardstudio_save_denied"
                    showSaveInfo = true
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, _ in
                Task { @MainActor in
                    saveMessage = success ? "cardstudio_save_ok" : "cardstudio_save_failed"
                    showSaveInfo = true
                }
            }
        }
    }
}

// MARK: - Fotos verkleinern

enum SeasonPhotos {
    /// Für Collage und Auswahl reichen kleine Bilder – spart Speicher, auch
    /// wenn jemand hundert Besuchsfotos hat.
    static func downscale(_ image: UIImage, maxDimension: CGFloat = 600) -> UIImage {
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        guard scale < 1 else { return image }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
    }
}
