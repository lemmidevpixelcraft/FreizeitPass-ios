import SwiftUI

// The width belongs to this dashboard region, not to the screen or TabView.
private struct DashboardContentWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 390
}

extension EnvironmentValues {
    var dashboardContentWidth: CGFloat {
        get { self[DashboardContentWidthKey.self] }
        set { self[DashboardContentWidthKey.self] = newValue }
    }
}

struct DashboardWidthReader<Content: View>: View {
    @Environment(\.dashboardContentWidth) private var width
    let content: (CGFloat) -> Content

    init(@ViewBuilder content: @escaping (CGFloat) -> Content) { self.content = content }
    var body: some View { content(width) }
}

/// One feed on a small window; two independently scrollable regions when
/// there is room. Uses available container width; no fold-posture detection.
struct AdaptiveDashboardLayout<Summary: View, Activity: View>: View {
    let summary: Summary
    let activity: Activity

    init(@ViewBuilder summary: () -> Summary, @ViewBuilder activity: () -> Activity) {
        self.summary = summary()
        self.activity = activity()
    }

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width >= 760 {
                HStack(alignment: .top, spacing: 0) {
                    DashboardRegion { summary }
                    DashboardRegion { activity }
                }
            } else {
                singleRegion
            }
        }
    }

    private var singleRegion: some View {
        DashboardRegion {
            summary
            activity
        }
    }
}

private struct DashboardRegion<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        GeometryReader { geometry in
            let width = min(600, max(0, geometry.size.width - 32))
            ScrollView {
                VStack(spacing: 18) { content }
                    .frame(width: width)
                    .environment(\.dashboardContentWidth, width)
                    .padding(.vertical, 16)
                    .frame(width: geometry.size.width, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
