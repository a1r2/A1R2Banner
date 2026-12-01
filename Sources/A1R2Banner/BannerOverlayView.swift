// Copyright © 2026 Adriano Rossi Ramos / A1R2
//
// This file was created under the direction and creative control of the
// copyright holder, with assistance from AI tools (Claude/Prometheus/OpenClaw).
// Architectural decisions, requirements, and design are solely the work
// of the human author.
//
// All rights reserved.


import SwiftUI

/// The historical full-host presenters remain in global enqueue order. Actual
/// content measurements feed their native animatable offsets, never proposals.
struct BannerOverlayView<Banner: BannerPresentable>: View {
    @ObservedObject var manager: BannerManager<Banner>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bannerViewportSize) private var viewport
    @Environment(\.bannerReferenceShortEdge) private var referenceShortEdge
    @State private var measured: [UUID: CGSize] = [:]

    var body: some View {
        ZStack {
            ForEach(manager.items.sorted { $0.when < $1.when }) { item in
                presenter(item)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: manager.items.map(\.id)) { _, ids in
            measured = measured.filter { ids.contains($0.key) }
        }
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
    }

    private func presenter(_ item: BannerItem<Banner>) -> some View {
        var offset: CGFloat = 0
        let props = item.banner.bannerProperties
        if props.stacks && !props.position.isTopAnchored {
            for previous in manager.items {
                if previous.id == item.id { break }
                let other = previous.banner.bannerProperties
                if other.stacks && other.position == props.position,
                   let size = measured[previous.id] {
                    offset -= size.height + BannerSizing.dimension(manager.layoutStackGap, fallback: 16)
                }
            }
        }
        // Direct stackOffset is in content points; measured pile space is in
        // host points. Avoid applying the explicit scale twice.
        var view = BannerView(banner: item.banner, duration: item.duration,
                              stackOffset: offset / BannerSizing.renderScale(props.renderScale,
                                  viewport: viewport, referenceShortEdge: referenceShortEdge))
        view.onMeasure = { size in
            if measured[item.id] != size { measured[item.id] = size }
        }
        return view
    }
}
