// Copyright © 2026 Adriano Rossi Ramos / A1R2
//
// This file was created under the direction and creative control of the
// copyright holder, with assistance from AI tools (Claude/Prometheus/OpenClaw).
// Architectural decisions, requirements, and design are solely the work
// of the human author.
//
// All rights reserved.


import SwiftUI

private struct BannerViewportSizeKey: EnvironmentKey {
    static let defaultValue: CGSize? = nil
}
private struct BannerReferenceShortEdgeKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}
extension EnvironmentValues {
    var bannerViewportSize: CGSize? {
        get { self[BannerViewportSizeKey.self] }
        set { self[BannerViewportSizeKey.self] = newValue }
    }
    var bannerReferenceShortEdge: CGFloat? {
        get { self[BannerReferenceShortEdgeKey.self] }
        set { self[BannerReferenceShortEdgeKey.self] = newValue }
    }
}

/// An expanding root for banners that share a viewport sizing reference.
/// Place app controls/padding inside this container: they may reserve placement
/// space without shrinking the proportional sizing reference. This reads local
/// geometry only and does not change safe-area placement of the content.
public struct BannerViewport<Content: View>: View {
    private let referenceShortEdge: CGFloat?
    private let includesSafeArea: Bool
    private let content: Content

    /// referenceShortEdge optionally replaces idiom-based default artwork scaling
    /// with viewport scaling (for example 1080 for artwork designed at 1080p).
    /// Explicit renderScale values remain authoritative for intrinsic content.
    public init(referenceShortEdge: CGFloat? = nil, includesSafeArea: Bool = false,
                @ViewBuilder content: () -> Content) {
        self.referenceShortEdge = referenceShortEdge
        self.includesSafeArea = includesSafeArea
        self.content = content()
    }

    public var body: some View {
        GeometryReader { geometry in
            let insets = includesSafeArea ? geometry.safeAreaInsets : EdgeInsets()
            let size = CGSize(width: geometry.size.width + insets.leading + insets.trailing,
                              height: geometry.size.height + insets.top + insets.bottom)
            content
                .environment(\.bannerViewportSize, size)
                .environment(\.bannerReferenceShortEdge, referenceShortEdge)
        }
    }
}

public extension View {
    /// Overlays the banner stack driven by `manager` on top of this view.
    /// Attach once on a root/container view.
    func bannerOverlay<Banner: BannerPresentable>(_ manager: BannerManager<Banner>) -> some View {
        overlay { BannerOverlayView(manager: manager) }
    }

    /// Supplies a viewport reference to queued banners without changing the
    /// wrapped app content's layout. Use this on a finite root container.
    func bannerOverlay<Banner: BannerPresentable>(_ manager: BannerManager<Banner>,
                                                referenceShortEdge: CGFloat,
                                                includesSafeArea: Bool = false) -> some View {
        overlay {
            BannerViewport(referenceShortEdge: referenceShortEdge, includesSafeArea: includesSafeArea) {
                BannerOverlayView(manager: manager)
            }
        }
    }
}
