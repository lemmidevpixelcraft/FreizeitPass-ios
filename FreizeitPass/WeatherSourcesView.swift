import SwiftUI
import WeatherKit

// Transfer only URL values across tasks. WeatherAttribution itself is only
// Sendable starting with iOS 26; the app also supports earlier iOS versions.
nonisolated private struct WeatherSourceAttribution: Codable, Sendable {
    let legalPageURL: URL
    let combinedMarkLightURL: URL
    let combinedMarkDarkURL: URL

    init(_ value: WeatherAttribution) {
        legalPageURL = value.legalPageURL
        combinedMarkLightURL = value.combinedMarkLightURL
        combinedMarkDarkURL = value.combinedMarkDarkURL
    }
}

private actor WeatherAttributionStore {
    static let shared = WeatherAttributionStore()
    private var cached: WeatherSourceAttribution?
    private var pending: Task<WeatherSourceAttribution?, Never>?

    func attribution() async -> WeatherSourceAttribution? {
        if let cached { return cached }
        if let pending { return await pending.value }
        let task = Task<WeatherSourceAttribution?, Never> {
            // Preserve attribution across temporary network outages.
            do {
                let response = try await WeatherKit.WeatherService.shared.attribution
                let value = WeatherSourceAttribution(response)
                if let data = try? JSONEncoder().encode(value) {
                    UserDefaults.standard.set(data, forKey: "appleWeatherAttributionURLs_v1")
                }
                return value
            } catch {
                guard let data = UserDefaults.standard.data(forKey: "appleWeatherAttributionURLs_v1") else { return nil }
                return try? JSONDecoder().decode(WeatherSourceAttribution.self, from: data)
            }
        }
        pending = task
        let value = await task.value
        cached = value
        pending = nil
        return value
    }
}

/// Attribution for the app’s weather service.
struct WeatherSourcesView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var attribution: WeatherSourceAttribution?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { credits }
            VStack(alignment: .leading, spacing: 5) { credits }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .task { attribution = await WeatherAttributionStore.shared.attribution() }
    }

    @ViewBuilder private var credits: some View {
        Text("weather_sources")
        if let attribution {
            Link(destination: attribution.legalPageURL) {
                AsyncImage(url: colorScheme == .dark ? attribution.combinedMarkLightURL : attribution.combinedMarkDarkURL) { image in
                    image.resizable().renderingMode(.template).scaledToFit().frame(width: 90, height: 18)
                } placeholder: {
                    Label("Weather", systemImage: "apple.logo")
                }
            }
            .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityLabel(Text("Apple Weather"))
        } else {
            Link(destination: URL(string: "https://developer.apple.com/weatherkit/data-source-attribution/")!) {
                Label("Weather", systemImage: "apple.logo")
            }
            .accessibilityLabel(Text("Apple Weather"))
        }
    }
}
