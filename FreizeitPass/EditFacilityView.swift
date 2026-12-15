//
//  EditFacilityView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData
internal import CoreLocation
import PhotosUI

struct EditFacilityView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme

    private var existing: Facility?
    @State private var name = ""
    @State private var category: Category = .bergbahn
    @State private var lat = ""
    @State private var lon = ""
    @State private var address = ""
    @State private var hours = ""
    @State private var price = ""
    @State private var summerPrice = ""
    @State private var winterPrice = ""
    @State private var website = ""
    @State private var notes = ""
    @State private var maxFree = ""
    @State private var hasTimeLimit = false
    @State private var timeLimitMin = ""
    @State private var onePerDay = false

    @State private var geocoding = false
    @State private var geocodeFailed = false
    @State private var showLocationPicker = false
    @State private var season: FacilitySeason = .yearRound
    @State private var occupancyURL = ""
    @State private var facilityDescription = ""
    @State private var photoData: Data?

    init(facility: Facility? = nil) {
        self.existing = facility
        if let f = facility {
            _name = State(initialValue: f.name)
            _category = State(initialValue: f.category)
            _lat = State(initialValue: f.latitude == 0 ? "" : String(f.latitude))
            _lon = State(initialValue: f.longitude == 0 ? "" : String(f.longitude))
            _address = State(initialValue: f.address)
            _hours = State(initialValue: f.openingHours)
            _price = State(initialValue: f.normalPrice == 0 ? "" : String(f.normalPrice))
            _summerPrice = State(initialValue: f.summerPrice == 0 ? "" : String(f.summerPrice))
            _winterPrice = State(initialValue: f.winterPrice == 0 ? "" : String(f.winterPrice))
            _website = State(initialValue: f.websiteURL)
            _notes = State(initialValue: f.notes)
            _maxFree = State(initialValue: f.maxFreeEntries == 0 ? "" : String(f.maxFreeEntries))
            _hasTimeLimit = State(initialValue: f.timeLimitMinutes > 0)
            _timeLimitMin = State(initialValue: f.timeLimitMinutes == 0 ? "" : String(f.timeLimitMinutes))
            _onePerDay = State(initialValue: f.oneEntryPerDay)
            _season = State(initialValue: f.season)
            _occupancyURL = State(initialValue: f.occupancyURL)
            _facilityDescription = State(initialValue: f.facilityDescription)
            _photoData = State(initialValue: f.photoData)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("edit_general") {
                    TextField("name_field", text: $name)
                    Picker("category_label", selection: $category) {
                        ForEach(Category.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
                    }
                    TextField("address_label", text: $address)
                    TextField("hours_label", text: $hours)
                    TextField("desc_field", text: $facilityDescription, axis: .vertical)
                    TextField("website_field", text: $website)
                        .keyboardType(.URL).textInputAutocapitalization(.never)
                    Picker("season_field", selection: $season) {
                        Text("season_year_round").tag(FacilitySeason.yearRound)
                        Text("season_summer").tag(FacilitySeason.summer)
                        Text("season_winter").tag(FacilitySeason.winter)
                    }
                    TextField("occupancy_field", text: $occupancyURL)
                        .keyboardType(.URL).textInputAutocapitalization(.never)
                }

                Section("edit_price") {
                    TextField("normal_entry_label", text: $price).keyboardType(.decimalPad)
                    TextField("summer_price_field", text: $summerPrice).keyboardType(.decimalPad)
                    TextField("winter_price_field", text: $winterPrice).keyboardType(.decimalPad)
                }

                Section {
                    TextField("limit_max_entries_field", text: $maxFree).keyboardType(.numberPad)
                    Toggle("limit_has_time", isOn: $hasTimeLimit)
                    if hasTimeLimit {
                        TextField("limit_minutes_field", text: $timeLimitMin).keyboardType(.numberPad)
                    }
                    Toggle("limit_one_per_day", isOn: $onePerDay)
                } header: { Text("limit_section") } footer: { Text("limit_help") }

                Section {
                    Button {
                        Task { await geocode() }
                    } label: {
                        HStack {
                            Label("geocode_button", systemImage: "mappin.and.ellipse")
                            Spacer()
                            if geocoding { ProgressView() }
                        }
                    }
                    .disabled(address.isEmpty || geocoding)
                    Button {
                        showLocationPicker = true
                    } label: {
                        Label("loc_pick_on_map", systemImage: "map")
                    }
                    if geocodeFailed {
                        Text("geocode_failed").font(.caption).foregroundStyle(.orange)
                    }
                    TextField("lat_field", text: $lat).keyboardType(.numbersAndPunctuation)
                    TextField("lon_field", text: $lon).keyboardType(.numbersAndPunctuation)
                    Text("coords_hint").font(.caption).foregroundStyle(.secondary)
                } header: { Text("edit_coords") }

                Section("notes_section") {
                    TextField("notes_field", text: $notes, axis: .vertical)
                }
            }
            .navigationTitle(existing == nil ? "new_facility" : "edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("save") { save() }.disabled(name.isEmpty) }
            }
            .keyboardDoneButton()
            .sheet(isPresented: $showLocationPicker) {
                LocationPickerView(
                    initialName: name.isEmpty ? address : name,
                    start: currentCoord()) { coord in
                        lat = String(format: "%.5f", coord.latitude)
                        lon = String(format: "%.5f", coord.longitude)
                    }
            }
        }
    }

    private func currentCoord() -> CLLocationCoordinate2D? {
        let la = Double(lat.replacingOccurrences(of: ",", with: ".")) ?? 0
        let lo = Double(lon.replacingOccurrences(of: ",", with: ".")) ?? 0
        return (la != 0 || lo != 0) ? CLLocationCoordinate2D(latitude: la, longitude: lo) : nil
    }

    private func geocode() async {
        geocodeFailed = false; geocoding = true
        if let c = await GeoCoder.coordinates(for: address) {
            lat = String(format: "%.5f", c.latitude)
            lon = String(format: "%.5f", c.longitude)
        } else {
            geocodeFailed = true
        }
        geocoding = false
    }

    private func save() {
        let latD = Double(lat.replacingOccurrences(of: ",", with: ".")) ?? 0
        let lonD = Double(lon.replacingOccurrences(of: ",", with: ".")) ?? 0
        let priceD = Double(price.replacingOccurrences(of: ",", with: ".")) ?? 0
        let summerD = Double(summerPrice.replacingOccurrences(of: ",", with: ".")) ?? 0
        let winterD = Double(winterPrice.replacingOccurrences(of: ",", with: ".")) ?? 0
        let freeI = Int(maxFree) ?? 0
        let timeI = hasTimeLimit ? (Int(timeLimitMin) ?? 0) : 0
        if let f = existing {
            f.name = name; f.category = category; f.latitude = latD; f.longitude = lonD
            f.address = address; f.openingHours = hours; f.normalPrice = priceD
            f.summerPrice = summerD; f.winterPrice = winterD
            f.websiteURL = website; f.notes = notes
            f.maxFreeEntries = freeI; f.timeLimitMinutes = timeI; f.oneEntryPerDay = onePerDay
            f.season = season; f.occupancyURL = occupancyURL
            f.facilityDescription = facilityDescription; f.photoData = photoData
            // eingebauten Eintrag als geändert markieren, damit ein Seed-Update ihn nicht überschreibt
            if !f.isUserAdded { f.isUserEdited = true }
        } else {
            let f = Facility(name: name, category: category, latitude: latD, longitude: lonD,
                             address: address, openingHours: hours, normalPrice: priceD,
                             maxFreeEntries: freeI, timeLimitMinutes: timeI, oneEntryPerDay: onePerDay,
                             notes: notes, websiteURL: website)
            f.summerPrice = summerD; f.winterPrice = winterD
            f.season = season; f.occupancyURL = occupancyURL
            f.facilityDescription = facilityDescription; f.photoData = photoData
            f.isUserAdded = true
            context.insert(f)
        }
        try? context.save()
        dismiss()
    }
}
