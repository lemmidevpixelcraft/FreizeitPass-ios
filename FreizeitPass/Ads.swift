// Google AdMob: native Anzeigenkarten in der kostenlosen Version.
import SwiftUI
import Combine
import UIKit

#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UserMessagingPlatform
import AppTrackingTransparency
#endif

@MainActor
final class AdsManager: ObservableObject {
    static let shared = AdsManager()
    /// SDK initialisiert UND UMP erlaubt Anzeigenanfragen.
    @Published private(set) var isReady = false
    private var didStart = false
    private var sdkStarting = false
    private var sdkReady = false

    enum Slot {
        case facilities, bonus, dashboard
        var keyPrefix: String {
            switch self {
            case .facilities: return "facilities"
            case .bonus: return "bonus"
            case .dashboard: return "dashboard"
            }
        }
    }

    static var nativeUnitID: String {
        #if DEBUG
        return "ca-app-pub-3940256099942544/3986624511"
        #else
        return "ca-app-pub-2813417014936469/3525568535"
        #endif
    }

    private init() {}

    func start() {
        #if canImport(GoogleMobileAds)
        guard !didStart else { return }
        didStart = true
        gatherConsent()
        // UMP may already allow requests based on a previous session.
        updateRequestPermission()
        #endif
    }

    private func updateRequestPermission() {
        #if canImport(GoogleMobileAds)
        guard ConsentInformation.shared.canRequestAds else {
            isReady = false
            return
        }
        if sdkReady { isReady = true; return }
        guard !sdkStarting else { return }
        sdkStarting = true
        MobileAds.shared.start { _ in
            Task { @MainActor in
                let manager = AdsManager.shared
                manager.sdkReady = true
                manager.sdkStarting = false
                manager.isReady = ConsentInformation.shared.canRequestAds
            }
        }
        #endif
    }

    private func gatherConsent() {
        #if canImport(GoogleMobileAds)
        let parameters = RequestParameters()
        parameters.isTaggedForUnderAgeOfConsent = false
        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { error in
            Task { @MainActor in
                if let error {
                    #if DEBUG
                    print("[Ads] Consent: \(error.localizedDescription)")
                    #endif
                    self.updateRequestPermission()
                    return
                }
                ConsentForm.loadAndPresentIfRequired(from: Self.rootViewController()) { formError in
                    Task { @MainActor in
                        #if DEBUG
                        if let formError { print("[Ads] Consent form: \(formError.localizedDescription)") }
                        #endif
                        await Self.requestTrackingIfNeeded()
                        self.updateRequestPermission()
                    }
                }
            }
        }
        #endif
    }

    private static func requestTrackingIfNeeded() async {
        #if canImport(GoogleMobileAds)
        guard UIApplication.shared.applicationState == .active,
              ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        _ = await ATTrackingManager.requestTrackingAuthorization()
        #endif
    }

    func showPrivacyOptions() {
        #if canImport(GoogleMobileAds)
        ConsentForm.presentPrivacyOptionsForm(from: Self.rootViewController()) { _ in
            Task { @MainActor in self.updateRequestPermission() }
        }
        #endif
    }

    var privacyOptionsRequired: Bool {
        #if canImport(GoogleMobileAds)
        return ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        #else
        return false
        #endif
    }

    static func rootViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var controller = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        else { return nil }
        while let presented = controller.presentedViewController { controller = presented }
        return controller
    }
}

/// Existing placements now render native cards rather than 320-point banners.
struct InlineAdRow: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var ads = AdsManager.shared
    let slot: AdsManager.Slot
    let position: Int

    var body: some View {
        Group {
            #if canImport(GoogleMobileAds)
            if !settings.isPro && ads.isReady {
                NativeInlineAdCard(slot: slot, position: position)
            }
            #endif
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .deleteDisabled(true)
        .environment(\.defaultMinListRowHeight, 0)
    }
}

enum AdPlacement {
    static let interval = 15
    static func showsAd(after index: Int, total: Int, every step: Int = interval) -> Bool {
        guard step > 0, total > step, index >= 0 else { return false }
        let position = index + 1
        return position % step == 0 && position < total
    }
}
