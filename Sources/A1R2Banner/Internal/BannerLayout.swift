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
    static func renderScale(_ value: CGFloat?, viewport: CGSize? = nil, referenceShortEdge: CGFloat? = nil) -> CGFloat {
        if let value { return scale(value) }
        if let viewport = validReference(viewport), let referenceShortEdge,
           referenceShortEdge.isFinite, referenceShortEdge > 0 {
            return scale(min(viewport.width, viewport.height) / referenceShortEdge)
        }
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad ? 0.5 : 0.4
        #else
        return 1
        #endif
    }

    /// Bottom-trailing piles use two-thirds of the host; other positions keep
    /// their horizontal half. Measurement, clipping and interaction agree.
    static func widthFraction(at position: BannerPosition, stacks: Bool) -> CGFloat {
        position == .bottomTrailing && stacks ? 2.0 / 3.0 : 0.5
    }

    static func contentWidth(_ hostWidth: CGFloat, at position: BannerPosition, stacks: Bool = false) -> CGFloat {
        let width = dimension(hostWidth, fallback: 0)
        return max(0, width * widthFraction(at: position, stacks: stacks) - 2 * inset(width))
    }

    static func allowsVerticalPile(at position: BannerPosition, stacks: Bool) -> Bool {
        position == .bottomTrailing && stacks
    }

    static func contentHeight(_ hostHeight: CGFloat, at position: BannerPosition, stacks: Bool) -> CGFloat {
        let height = dimension(hostHeight, fallback: 0)
        let allocation = allowsVerticalPile(at: position, stacks: stacks) ? height : height / 2
        return max(0, allocation - 2 * inset(height))
    }

    /// Permanent drawing/interaction bounds. Only a bottom-trailing pile can
    /// extend vertically into the upper half and horizontally to two-thirds.
    static func drawingBounds(_ bounds: CGRect, at position: BannerPosition,
                              direction: LayoutDirection, stacks: Bool = false, centersInHost: Bool = false) -> CGRect {
        let leading = position != .topTrailing && position != .bottomTrailing
        let left = leading == (direction == .leftToRight)
        let height = allowsVerticalPile(at: position, stacks: stacks) ? bounds.height : bounds.height / 2
        let width = bounds.width * widthFraction(at: position, stacks: stacks)
        let x = centersInHost ? bounds.midX - width / 2 : (left ? bounds.minX : bounds.maxX - width)
        return CGRect(x: x,
                      y: position.isTopAnchored ? bounds.minY : bounds.maxY - height,
                      width: width, height: height)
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

    static func proposal(host: ProposedViewSize, at position: BannerPosition, stacks: Bool,
                         relativeSize: CGSize?, referenceSize: CGSize? = nil,
                         viewport: CGSize? = nil, consumed: CGFloat = 0) -> ProposedViewSize {
        let width = dimension(host.width, fallback: 0)
        let height = host.height.map { dimension($0, fallback: 0) }
        let availableWidth = contentWidth(width, at: position, stacks: stacks)
        let availableHeight = height.map {
            max(0, contentHeight($0, at: position, stacks: stacks) - dimension(consumed, fallback: 0))
        }
        func relative(_ fraction: CGFloat?, host: CGFloat?, available: CGFloat?) -> CGFloat? {
            guard let fraction, fraction.isFinite, fraction >= 0,
                  let host, let available else { return available }
            return min(available, host * min(1, fraction))
        }
        let shortEdge = validReference(viewport).map { min($0.width, $0.height) }
            ?? height.map { min(width, $0) }
        let target = ProposedViewSize(width: relative(relativeSize?.width, host: shortEdge, available: availableWidth),
                                      height: relative(relativeSize?.height, host: shortEdge, available: availableHeight))
        if relativeSize != nil, let referenceSize = validReference(referenceSize),
           let targetWidth = target.width, let targetHeight = target.height {
            let aspectRatio = referenceSize.width / referenceSize.height
            let fittedWidth = min(targetWidth, targetHeight * aspectRatio)
            let fittedHeight = min(targetHeight, fittedWidth / aspectRatio)
            return ProposedViewSize(width: fittedWidth, height: fittedHeight)
        }
        return target
    }

    static func validReference(_ size: CGSize?) -> CGSize? {
        guard let size, size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              (size.width / size.height).isFinite, size.width / size.height > 0 else { return nil }
        return size
    }
}

/// Measures native content under a finite width proposal. Explicit legacy art
/// scales are opt-in: both the proposal and reported footprint account for them.
struct BannerContentLayout: Layout {
    var maximumWidth: CGFloat
    var scale: CGFloat = 1
    var fillsProposal = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let limit = BannerSizing.limit(proposal, maximumWidth: maximumWidth)
        if fillsProposal, proposal.height != nil { return limit }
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
struct BannerRelativeSizeKey: LayoutValueKey {
    static let defaultValue: CGSize? = nil
}
struct BannerReferenceSizeKey: LayoutValueKey {
    static let defaultValue: CGSize? = nil
}

/// Measured placement only. Subviews remain in enqueue order for drawing, while
/// each bottom position accumulates its own actual content heights. Each banner
/// receives a quadrant proposal, except for the wider bottom-trailing vertical piles.
struct BannerRegionLayout: Layout {
    var position: BannerPosition? = nil
    var spacing: CGFloat = 16
    var viewport: CGSize? = nil
    var centersInHost = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let idealWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = BannerSizing.dimension(proposal.width, fallback: 2 * (idealWidth + 40))
        var used: [BannerPosition: CGFloat] = [:]
        var height: CGFloat = 0
        for view in subviews {
            let anchor = position ?? view[BannerPositionKey.self]
            let stacks = view[BannerStacksKey.self]
            let available = BannerSizing.proposal(host: ProposedViewSize(width: width, height: proposal.height),
                at: anchor, stacks: stacks, relativeSize: view[BannerRelativeSizeKey.self],
                referenceSize: view[BannerReferenceSizeKey.self], viewport: viewport)
            let measured = view.sizeThatFits(available).height
            let piles = stacks && !anchor.isTopAnchored
            let required = (piles ? used[anchor, default: 0] : 0) + measured
            if piles { used[anchor] = required + gap }
            let requiredHost = BannerSizing.allowsVerticalPile(at: anchor, stacks: stacks)
                ? required + 40 : 2 * (required + 40)
            height = max(height, requiredHost)
        }
        return CGSize(width: width, height: BannerSizing.dimension(proposal.height, fallback: height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let region = bounds.insetBy(dx: BannerSizing.inset(bounds.width), dy: BannerSizing.inset(bounds.height))
        var used: [BannerPosition: CGFloat] = [:]
        for view in subviews {
            let anchor = position ?? view[BannerPositionKey.self]
            let stacks = view[BannerStacksKey.self] && !anchor.isTopAnchored
            let consumed = stacks ? used[anchor, default: 0] : 0
            let available = BannerSizing.proposal(host: ProposedViewSize(bounds.size), at: anchor,
                stacks: view[BannerStacksKey.self], relativeSize: view[BannerRelativeSizeKey.self],
                referenceSize: view[BannerReferenceSizeKey.self], viewport: viewport, consumed: consumed)
            let size = view.sizeThatFits(available)
            let x: CGFloat
            switch anchor {
            case .topLeading, .bottomLeading: x = region.minX
            case .topTrailing, .bottomTrailing: x = region.maxX - size.width
            case .topCenter, .bottomCenter:
                x = bounds.minX + bounds.width * (centersInHost ? 0.5 : 0.25) - size.width / 2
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
/// Resolves moving content anchors inside the host. Geometry is read only for
/// interaction: these rectangles never participate in measurement or placement.
struct BannerHostHits: ViewModifier {
    var position: BannerPosition = .topCenter
    var stacks = false
    var centersInHost = false
    @Environment(\.layoutDirection) private var direction
    @State private var rects: [CGRect] = []
    func body(content: Content) -> some View {
        content
            .backgroundPreferenceValue(BannerHitAnchors.self) { anchors in
                Color.clear
                    .onGeometryChange(for: [CGRect].self) { geometry in
                        let boundary = BannerSizing.drawingBounds(CGRect(origin: .zero, size: geometry.size),
                                                                 at: position, direction: direction, stacks: stacks, centersInHost: centersInHost)
                        return anchors.compactMap {
                            let rect = geometry[$0.bounds].intersection(boundary)
                            return rect.isNull || rect.isEmpty ? nil : rect
                        }
                    } action: { rects = $0 }
                    .allowsHitTesting(false)
            }
            .contentShape(BannerHitShape(rects: rects))
            .allowsHitTesting(!rects.isEmpty)
    }
}

/// Clip after native presentation so oversized descendants, transition travel
/// and spring overshoot cannot draw outside the allocated quadrant.
struct BannerHostBoundary: Shape {
    // Bounds already resolve semantic leading/trailing into physical coordinates.
    nonisolated var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    var position: BannerPosition
    var direction: LayoutDirection
    var stacks = false
    var centersInHost = false
    func path(in bounds: CGRect) -> Path {
        Path { $0.addRect(BannerSizing.drawingBounds(bounds, at: position, direction: direction, stacks: stacks, centersInHost: centersInHost)) }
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
