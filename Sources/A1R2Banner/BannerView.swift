// Copyright © 2026 Adriano Rossi Ramos / A1R2
//
// This file was created under the direction and creative control of the
// copyright holder, with assistance from AI tools (Claude/Prometheus/OpenClaw).
// Architectural decisions, requirements, and design are solely the work
// of the human author.
//
// All rights reserved.


import SwiftUI

/// Renders one banner: content from `banner.makeContent()`, anchored per
/// `banner.bannerProperties.position`.
///
/// The host defines the usable region. Content is measured inside it, with a
/// bounded preferred width and height within its host quadrant. Only a
/// bottom-trailing pile may extend vertically beyond its quadrant and use
/// two-thirds of the host width.
/// Default art scale preserves the original iPhone/iPad proportions.
/// Relative reference artwork instead scales uniformly with the local host.
/// Safe-area policy belongs to the host. Honors Reduce Motion and VoiceOver.
public struct BannerView<Banner: BannerPresentable>: View {
    let banner: Banner
    /// Effective visible duration. `nil` uses `bannerProperties.duration`. The
    /// queue passes the per-enqueue override so the exit animation and the model
    /// removal use the same configured duration (their clocks start separately).
    var duration: TimeInterval?
    /// Signed vertical translation, multiplied by the effective renderScale.
    /// Manager overlays accumulate actual measured content heights.
    var stackOffset: CGFloat
    var onMeasure: ((CGSize) -> Void)?
    @Environment(\.layoutDirection) private var direction
    @Environment(\.bannerViewportSize) private var viewport

    public init(banner: Banner, duration: TimeInterval? = nil, stackOffset: CGFloat = 0) {
        self.banner = banner
        self.duration = duration
        self.stackOffset = stackOffset
    }

    #if os(iOS)
    @available(*, deprecated, message: "Layout uses the host region; placement no longer affects rendering. Use init(banner:duration:stackOffset:).")
    public init(banner: Banner, placement: BannerPlacement, duration: TimeInterval? = nil, stackOffset: CGFloat = 0) {
        self.init(banner: banner, duration: duration, stackOffset: stackOffset)
    }
    #endif

    public var body: some View {
        let properties = banner.bannerProperties
        let centered = properties.position == .topCenter && properties.centersInHost
        BannerRegionLayout(position: properties.position, viewport: viewport, centersInHost: centered) {
            BannerPresentation(banner: banner, duration: duration, stackOffset: stackOffset, onMeasure: onMeasure)
                .layoutValue(key: BannerStacksKey.self, value: banner.bannerProperties.stacks)
                .layoutValue(key: BannerRelativeSizeKey.self, value: banner.bannerProperties.relativeSize)
                .layoutValue(key: BannerReferenceSizeKey.self, value: banner.bannerProperties.frame)
        }
        .clipShape(BannerHostBoundary(position: properties.position, direction: direction,
                                      stacks: properties.stacks, centersInHost: centered))
        .modifier(BannerHostHits(position: properties.position, stacks: properties.stacks, centersInHost: centered))
    }
}

/// Intrinsic, bounded content stays measured throughout its show/dismiss cycle.
/// Presentation transforms its drawing without changing stack allocation.
struct BannerPresentation<Banner: BannerPresentable>: View {
    let banner: Banner
    var duration: TimeInterval?
    var stackOffset: CGFloat = 0
    var onMeasure: ((CGSize) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bannerViewportSize) private var viewport
    @Environment(\.bannerReferenceShortEdge) private var referenceShortEdge
    @State private var showBannerView = false
    @State private var didStart = false
    @State private var exitCompleted = false
    @State private var dismissTask: Task<Void, Never>?

    private var props: BannerProperties { banner.bannerProperties }
    private var effectiveDuration: TimeInterval { duration ?? props.duration }

    var body: some View {
        BannerTransitionLayout(retainsExitAllocation: !exitCompleted) {
            if showBannerView {
                Group {
                    if props.relativeSize != nil, let reference = BannerSizing.validReference(props.frame) {
                        GeometryReader { geometry in
                            let fittedScale = min(geometry.size.width / reference.width,
                                                  geometry.size.height / reference.height)
                            artwork(scale: fittedScale.isFinite && fittedScale > 0 ? fittedScale : 1)
                        }
                    } else {
                        artwork(scale: scale)
                    }
                }
                .clipped()
                .contentShape(Rectangle())
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    onMeasure?(size)
                }
                .anchorPreference(key: BannerHitAnchors.self, value: .bounds) {
                    [BannerHitAnchor(bounds: $0)]
                }
                .padding(20)
                .transition(presentationTransition)
                .accessibilityLabelIfPresent(props.accessibilityLabel)
            }
        }
        .offset(y: stackOffset * scale)
        .onAppear {
            guard !didStart else { return }
            didStart = true
            showBanner()
        }
        .onDisappear {
            dismissTask?.cancel()
            dismissTask = nil
        }
    }

    private var presentationTransition: AnyTransition {
        if reduceMotion { return .opacity }
        if BannerSizing.allowsVerticalPile(at: props.position, stacks: props.stacks),
           props.showFrom == .trailing {
            // A full-width pile row has little space between its resting frame
            // and the two-thirds clip. A spring can carry it through that clip.
            return .modifier(active: BoundedTrailingSlide(progress: 1),
                             identity: BoundedTrailingSlide(progress: 0))
        }
        return .move(edge: props.showFrom)
    }

    private var scale: CGFloat {
        BannerSizing.renderScale(props.renderScale, viewport: viewport, referenceShortEdge: referenceShortEdge)
    }

    private func artwork(scale: CGFloat) -> some View {
        BannerContentLayout(maximumWidth: props.relativeSize == nil ? props.maximumWidth : .greatestFiniteMagnitude,
                            scale: scale, fillsProposal: props.relativeSize != nil) {
            banner.makeContent().scaleEffect(scale, anchor: .topLeading)
        }
    }

    private func showBanner() {
        let animation = reduceMotion ? nil : props.showAnimation
        withAnimation(animation) {
            showBannerView = true
        }
        if let label = props.accessibilityLabel {
            AccessibilityNotification.Announcement(label).post()
        }
        dismissBanner(with: animation, after: effectiveDuration)
    }

    private func dismissBanner(with animationType: Animation?, after delay: TimeInterval) {
        guard delay.isFinite else { return }
        dismissTask?.cancel()
        dismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(animationType, completionCriteria: .removed) {
                showBannerView = false
            } completion: {
                // Retirement, not measured geometry, releases the empty layout.
                // .removed includes spring overshoot and native transition lifetime.
                withTransaction(Transaction(animation: nil)) {
                    exitCompleted = true
                }
            }
        }
    }
}

/// Slide across the same padded row width, without drawing inward past rest.
private struct BoundedTrailingSlide: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let travel = max(0, progress)
        // SwiftUI mirrors this horizontal offset in right-to-left layouts.
        return content.visualEffect { view, geometry in
            view.offset(x: geometry.size.width * travel)
        }
    }
}

private extension View {
    @ViewBuilder
    func accessibilityLabelIfPresent(_ label: String?) -> some View {
        if let label {
            self.accessibilityElement(children: .ignore).accessibilityLabel(Text(label))
        } else {
            self
        }
    }
}
