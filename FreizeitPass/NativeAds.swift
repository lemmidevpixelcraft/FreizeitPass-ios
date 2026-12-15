import SwiftUI
import Combine
import UIKit

#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UserMessagingPlatform

/// Owns an ad, not a cached UIView. Different rows/windows never share a
/// NativeAdView; SwiftUI can resize or move each card independently.
@MainActor
private final class NativeAdModel: NSObject, ObservableObject, NativeAdLoaderDelegate {
    @Published private(set) var ad: NativeAd?
    private var loader: AdLoader?
    private var loadedAt: Date?
    private var attemptedAt: Date?

    func loadIfNeeded(placement: String) {
        guard UIApplication.shared.applicationState == .active,
              AdsManager.shared.isReady, ConsentInformation.shared.canRequestAds else { return }
        let now = Date()
        if ad != nil, let loadedAt, now.timeIntervalSince(loadedAt) < 55 * 60 { return }
        // Failed or timed-out requests are retried only while this row is
        // visible, and at most once a minute. Never reload during layout.
        if let attemptedAt, now.timeIntervalSince(attemptedAt) < 60 { return }
        cancelPending()
        ad = nil
        attemptedAt = now
        let mediaOptions = NativeAdMediaAdLoaderOptions()
        mediaOptions.mediaAspectRatio = .landscape
        let requestLoader = AdLoader(adUnitID: AdsManager.nativeUnitID,
                                     rootViewController: nil,
                                     adTypes: [.native], options: [mediaOptions])
        requestLoader.delegate = self
        loader = requestLoader
        #if DEBUG
        print("[Ads] Native request: \(placement)")
        #endif
        requestLoader.load(Request())
    }

    func cancelPending() {
        loader?.delegate = nil
        loader = nil
    }

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        guard loader === adLoader, AdsManager.shared.isReady,
              ConsentInformation.shared.canRequestAds else { return }
        loadedAt = Date()
        ad = nativeAd
        loader = nil
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        guard loader === adLoader else { return }
        loader = nil
        #if DEBUG
        print("[Ads] Native load failed: \(error.localizedDescription)")
        #endif
    }
}

struct NativeInlineAdCard: View {
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = NativeAdModel()
    let slot: AdsManager.Slot
    let position: Int

    var body: some View {
        VStack(spacing: 0) {
            if let ad = model.ad {
                NativeAdCardBridge(ad: ad, accent: UIColor(theme.c2),
                                   prominent: slot == .dashboard)
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
        }
        .task {
            // SwiftUI cancels this task when the placement disappears.
            while !Task.isCancelled {
                if scenePhase == .active { load() }
                do { try await Task.sleep(for: .seconds(60)) }
                catch { return }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { load() }
        }
        .onDisappear { model.cancelPending() }
    }

    private func load() {
        model.loadIfNeeded(placement: "\(slot.keyPrefix)-\(position)")
    }
}

private struct NativeAdCardBridge: UIViewRepresentable {
    let ad: NativeAd
    let accent: UIColor
    let prominent: Bool

    func makeUIView(context: Context) -> FreizeitNativeAdView {
        FreizeitNativeAdView()
    }

    func updateUIView(_ view: FreizeitNativeAdView, context: Context) {
        view.apply(ad: ad, accent: accent, prominent: prominent)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: FreizeitNativeAdView,
                     context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        // A video needs a MediaView of at least 120 x 120 points.
        guard width >= 200 else { return .zero }
        return uiView.fittingSize(width: width)
    }

    static func dismantleUIView(_ view: FreizeitNativeAdView, coordinator: ()) {
        view.nativeAd = nil
        view.mediaView?.mediaContent = nil
    }
}

/// All clickable assets are actual descendants of Google's NativeAdView.
/// Google owns click handling, impressions, and the AdChoices overlay.
private final class FreizeitNativeAdView: NativeAdView {
    private let stack = UIStackView()
    private let attribution = UILabel()
    private let headline = UILabel()
    private let advertiser = UILabel()
    private let bodyLabel = UILabel()
    private let icon = UIImageView()
    private let media = MediaView()
    private let action = UIButton(type: .system)
    private var mediaHeight: NSLayoutConstraint!
    private var prominent = false
    private var ratio: CGFloat = 16 / 9

    override init(frame: CGRect) {
        super.init(frame: frame)
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build() {
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 22
        layer.cornerCurve = .continuous
        layer.borderWidth = 1

        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])

        attribution.text = NSLocalizedString("ad_label", comment: "")
        attribution.font = .preferredFont(forTextStyle: .caption1)
        attribution.adjustsFontForContentSizeCategory = true
        attribution.numberOfLines = 0
        attribution.textColor = .secondaryLabel
        attribution.setContentHuggingPriority(.required, for: .horizontal)
        let reservedCorner = UIView()
        reservedCorner.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        let attributionRow = UIStackView(arrangedSubviews: [attribution, UIView(), reservedCorner])
        attributionRow.axis = .horizontal
        attributionRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 22).isActive = true
        stack.addArrangedSubview(attributionRow)

        icon.contentMode = .scaleAspectFit
        icon.clipsToBounds = true
        icon.layer.cornerRadius = 10
        let iconWidth = icon.widthAnchor.constraint(equalToConstant: 44)
        iconWidth.priority = .defaultHigh // A missing icon collapses within the stack.
        NSLayoutConstraint.activate([
            iconWidth, icon.heightAnchor.constraint(equalToConstant: 44)
        ])
        configureLabel(headline, style: .headline, color: .label)
        configureLabel(advertiser, style: .caption1, color: .secondaryLabel)
        configureLabel(bodyLabel, style: .subheadline, color: .secondaryLabel)
        let titles = UIStackView(arrangedSubviews: [headline, advertiser])
        titles.axis = .vertical
        titles.spacing = 3
        let titleRow = UIStackView(arrangedSubviews: [icon, titles])
        titleRow.axis = .horizontal
        titleRow.alignment = .top
        titleRow.spacing = 12
        stack.addArrangedSubview(titleRow)

        media.contentMode = .scaleAspectFit
        media.clipsToBounds = true
        media.layer.cornerRadius = 12
        media.backgroundColor = .tertiarySystemGroupedBackground
        mediaHeight = media.heightAnchor.constraint(equalToConstant: 140)
        mediaHeight.isActive = true
        stack.addArrangedSubview(media)
        stack.addArrangedSubview(bodyLabel)

        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 14,
                                                              bottom: 12, trailing: 14)
        action.configuration = configuration
        action.titleLabel?.numberOfLines = 0
        action.titleLabel?.textAlignment = .center
        action.titleLabel?.adjustsFontForContentSizeCategory = true
        let actionHeight = action.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        actionHeight.priority = .defaultHigh // Optional CTA can be hidden without conflicts.
        actionHeight.isActive = true
        // Register the asset, but let the SDK receive the touch.
        action.isUserInteractionEnabled = false
        stack.addArrangedSubview(action)

        headlineView = headline
        advertiserView = advertiser
        bodyView = bodyLabel
        iconView = icon
        mediaView = media
        callToActionView = action
    }

    private func configureLabel(_ label: UILabel, style: UIFont.TextStyle, color: UIColor) {
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        label.setContentCompressionResistancePriority(.required, for: .vertical)
    }

    func apply(ad: NativeAd, accent: UIColor, prominent: Bool) {
        self.prominent = prominent
        layer.borderColor = accent.withAlphaComponent(0.20).cgColor
        action.configuration?.baseBackgroundColor = accent
        action.configuration?.baseForegroundColor = .white
        // Resize/recolor without re-registering an already displayed ad.
        guard nativeAd !== ad else { return }
        nativeAd = nil
        headline.text = ad.headline
        advertiser.text = ad.advertiser
        advertiser.isHidden = ad.advertiser?.isEmpty != false
        bodyLabel.text = ad.body
        bodyLabel.isHidden = ad.body?.isEmpty != false
        icon.image = ad.icon?.image
        icon.isHidden = ad.icon?.image == nil
        action.configuration?.title = ad.callToAction
        action.isHidden = ad.callToAction?.isEmpty != false
        media.mediaContent = ad.mediaContent
        ratio = ad.mediaContent.aspectRatio > 0 ? CGFloat(ad.mediaContent.aspectRatio) : 16 / 9
        updatePresentationController(for: ad)
        // Assign only after every asset view has been populated.
        nativeAd = ad
        invalidateIntrinsicContentSize()
    }

    func fittingSize(width: CGFloat) -> CGSize {
        let contentWidth = max(120, width - 32)
        mediaHeight.constant = max(120, min(prominent ? 220 : 140, contentWidth / ratio))
        let size = systemLayoutSizeFitting(CGSize(width: width, height: 0),
                                           withHorizontalFittingPriority: .required,
                                           verticalFittingPriority: .fittingSizeLevel)
        return CGSize(width: width, height: ceil(size.height))
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let nativeAd { updatePresentationController(for: nativeAd) }
    }

    private func updatePresentationController(for ad: NativeAd) {
        // Use this card's scene; choosing an arbitrary connected scene can
        // present an ad click in the wrong window during Duo multitasking.
        guard var controller = window?.rootViewController else { return }
        while let presented = controller.presentedViewController { controller = presented }
        ad.rootViewController = controller
    }
}
#endif
