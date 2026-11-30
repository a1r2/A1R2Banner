import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Host geometry and artwork scale shared by measurement and placement.
enum BannerSizing {
    static func dimension(_ value: CGFloat?, fallback: CGFloat) -> CGFloat {
        guard let value, value.isFinite else { return fallback }
        return max(0, value)
    }

    static func scale(_ value: CGFloat?) -> CGFloat {
        guard let value, value.isFinite, value > 0 else { return 1 }
        return value
    }

    /// Preserve the original proportions of custom TV-sized artwork on iOS.
    /// Explicit scales (including native-size GlassBanner) remain authoritative.
    static func renderScale(_ value: CGFloat?) -> CGFloat {
        if let value { return scale(value) }
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad ? 0.5 : 0.4
        #else
        return 1
        #endif
    }

    /// Top corner content stays on its own side of the host midpoint, with
    /// the same decorative inset at the outer edge and at the middle.
    static func contentWidth(_ hostWidth: CGFloat, at position: BannerPosition) -> CGFloat {
        let width = dimension(hostWidth, fallback: 0)
        let inset = inset(width)
        switch position {
        case .topLeading, .topTrailing: return max(0, width / 2 - 2 * inset)
        default: return max(0, width - 2 * inset)
        }
    }

    /// A permanent drawing/interaction boundary, independent of content size
    /// and native transition transforms. Only top corners own a half-host.
    static func drawingBounds(_ bounds: CGRect, at position: BannerPosition,
                              direction: LayoutDirection) -> CGRect {
        let leading: Bool
        switch position {
        case .topLeading: leading = true
        case .topTrailing: leading = false
        default: return bounds
        }
        let left = leading == (direction == .leftToRight)
        return CGRect(x: left ? bounds.minX : bounds.midX, y: bounds.minY,
                      width: bounds.width / 2, height: bounds.height)
    }

    static func limit(_ proposal: ProposedViewSize, maximumWidth: CGFloat) -> CGSize {
        let maximum = dimension(maximumWidth, fallback: 560)
        return CGSize(width: min(dimension(proposal.width, fallback: maximum), maximum),
                      height: dimension(proposal.height, fallback: .greatestFiniteMagnitude))
    }

    static func footprint(_ measured: CGSize, limit: CGSize, scale: CGFloat) -> CGSize {
        CGSize(width: min(dimension(measured.width * scale, fallback: limit.width), limit.width),
               height: min(dimension(measured.height * scale, fallback: limit.height), limit.height))
    }

    static func inset(_ length: CGFloat) -> CGFloat { min(20, length / 10) }
}

/// Measures native content under a finite width proposal. Explicit legacy art
/// scales are opt-in: both the proposal and reported footprint account for them.
struct BannerContentLayout: Layout {
    var maximumWidth: CGFloat
    var scale: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let limit = BannerSizing.limit(proposal, maximumWidth: maximumWidth)
        let measured = content.sizeThatFits(contentProposal(limit))
        return BannerSizing.footprint(measured, limit: limit, scale: scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // Use the same bounds we reported, so placement cannot restore an
        // unbounded/fixed-size child's ideal dimensions as the wrapper's footprint.
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: contentProposal(bounds.size))
    }

    private func contentProposal(_ limit: CGSize) -> ProposedViewSize {
        ProposedViewSize(width: BannerSizing.dimension(limit.width / scale, fallback: .greatestFiniteMagnitude),
                         height: limit.height == .greatestFiniteMagnitude ? nil :
                            BannerSizing.dimension(limit.height / scale, fallback: .greatestFiniteMagnitude))
    }
}

struct BannerPositionKey: LayoutValueKey {
    static let defaultValue: BannerPosition = .topLeading
}
struct BannerStacksKey: LayoutValueKey {
    static let defaultValue = false
}

/// Measured placement only. Subviews remain in enqueue order for drawing, while
/// each bottom position accumulates its own actual content heights. Each banner
/// receives its own width proposal; top corners occupy independent half-hosts.
struct BannerRegionLayout: Layout {
    var position: BannerPosition? = nil
    var spacing: CGFloat = 16

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let idealWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = BannerSizing.dimension(proposal.width, fallback: idealWidth + 40)
        var used: [BannerPosition: CGFloat] = [:]
        var height: CGFloat = 0
        for view in subviews {
            let anchor = position ?? view[BannerPositionKey.self]
            let measured = view.sizeThatFits(ProposedViewSize(width: BannerSizing.contentWidth(width, at: anchor), height: nil)).height
            if view[BannerStacksKey.self] && !anchor.isTopAnchored {
                let previous = used[anchor, default: 0]
                height = max(height, previous + measured)
                used[anchor] = previous + measured + gap
            } else {
                height = max(height, measured)
            }
        }
        return CGSize(width: width, height: BannerSizing.dimension(proposal.height, fallback: height + 40))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let region = bounds.insetBy(dx: BannerSizing.inset(bounds.width), dy: BannerSizing.inset(bounds.height))
        var used: [BannerPosition: CGFloat] = [:]
        for view in subviews {
            let anchor = position ?? view[BannerPositionKey.self]
            let stacks = view[BannerStacksKey.self] && !anchor.isTopAnchored
            let consumed = stacks ? used[anchor, default: 0] : 0
            let available = ProposedViewSize(width: BannerSizing.contentWidth(bounds.width, at: anchor), height: max(0, region.height - consumed))
            let size = view.sizeThatFits(available)
            let x: CGFloat
            switch anchor {
            case .topLeading, .bottomLeading: x = region.minX
            case .topTrailing, .bottomTrailing: x = region.maxX - size.width
            case .topCenter, .bottomCenter: x = region.midX - size.width / 2
            }
            let y = anchor.isTopAnchored ? region.minY : region.maxY - consumed - size.height
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: available)
            if stacks { used[anchor] = min(region.height, consumed + size.height + gap) }
        }
    }

    private var gap: CGFloat { BannerSizing.dimension(spacing, fallback: 16) }
}

struct BannerHitAnchor {
    var bounds: Anchor<CGRect>
}
struct BannerHitAnchors: PreferenceKey {
    static let defaultValue: [BannerHitAnchor] = []
    static func reduce(value: inout [BannerHitAnchor], nextValue: () -> [BannerHitAnchor]) {
        value += nextValue()
    }
}
private struct BannerHitRects: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}

/// Resolves moving content anchors inside the host. Geometry is read only for
/// interaction: these rectangles never participate in measurement or placement.
struct BannerHostHits: ViewModifier {
    var position: BannerPosition = .topCenter
    @Environment(\.layoutDirection) private var direction
    @State private var rects: [CGRect] = []
    func body(content: Content) -> some View {
        content
            .backgroundPreferenceValue(BannerHitAnchors.self) { anchors in
                GeometryReader { geometry in
                    Color.clear.preference(key: BannerHitRects.self, value: anchors.compactMap {
                        let rest = geometry[$0.bounds]
                        let boundary = BannerSizing.drawingBounds(CGRect(origin: .zero, size: geometry.size),
                                                                 at: position, direction: direction)
                        let rect = rest.intersection(boundary)
                        return rect.isNull || rect.isEmpty ? nil : rect
                    })
                }.allowsHitTesting(false)
            }
            .onPreferenceChange(BannerHitRects.self) { rects = $0 }
            .contentShape(BannerHitShape(rects: rects))
            .allowsHitTesting(!rects.isEmpty)
    }
}

/// Clip after native presentation so oversized descendants, transition travel
/// and spring overshoot cannot draw into the opposite top corner's half.
struct BannerHostBoundary: Shape {
    // Bounds already resolve semantic leading/trailing into physical coordinates.
    nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    var position: BannerPosition
    var direction: LayoutDirection
    func path(in bounds: CGRect) -> Path {
        Path { $0.addRect(BannerSizing.drawingBounds(bounds, at: position, direction: direction)) }
    }
}

private struct BannerHitShape: Shape {
    nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    var rects: [CGRect]
    func path(in bounds: CGRect) -> Path {
        Path { path in for rect in rects { path.addRect(rect) } }
    }
}

/// Preserve the historical native transition's padded envelope while reporting
/// only bounded content size to the measured pile. The last placed footprint
/// survives conditional removal until native transition retirement. The presenter
/// then releases it. This cache never publishes geometry to state.
struct BannerTransitionLayout: Layout {
    var retainsExitAllocation = true
    struct Cache { var placed = CGSize.zero }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) {}
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard let child = subviews.first else {
            guard retainsExitAllocation else { return .zero }
            return CGSize(width: min(cache.placed.width, BannerSizing.dimension(proposal.width, fallback: cache.placed.width)),
                          height: min(cache.placed.height, BannerSizing.dimension(proposal.height, fallback: cache.placed.height)))
        }
        let size = child.sizeThatFits(padded(proposal))
        return CGSize(width: max(0, size.width - 40), height: max(0, size.height - 40))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        cache.placed = bounds.size
        subviews.first?.place(at: CGPoint(x: bounds.minX - 20, y: bounds.minY - 20),
                              anchor: .topLeading, proposal: padded(ProposedViewSize(bounds.size)))
    }
    private func padded(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { $0 + 40 }, height: proposal.height.map { $0 + 40 })
    }
}
