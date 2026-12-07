import XCTest
import SwiftUI
import A1R2Banner

private struct QuadrantBanner: BannerPresentable {
    var position: BannerPosition
    var key = 0
    var stacks = false
    var height: CGFloat = 900
    var animated = false
    var bannerProperties: BannerProperties {
        BannerProperties(frame: .zero, duration: animated ? 1.2 : .infinity, position: position,
                         showAnimation: animated ? .linear(duration: 0.6) : nil,
                         showFrom: position.isUpper ? .bottom : .top, renderScale: 1, stacks: stacks)
    }
    func makeContent() -> some View {
        Rectangle().fill(key == 0 ? Color.red : Color.blue).frame(width: 900, height: height)
    }
}
private extension BannerPosition {
    var isUpper: Bool { self == .topLeading || self == .topCenter || self == .topTrailing }
}
@MainActor
private final class QuadrantHostSize: ObservableObject {
    @Published var size = CGSize(width: 240, height: 120)
}
private struct ResizingQuadrants: View {
    @ObservedObject var host: QuadrantHostSize
    var body: some View {
        ZStack {
            BannerView(banner: QuadrantBanner(position: .topLeading))
            BannerView(banner: QuadrantBanner(position: .bottomTrailing, key: 1))
        }.frame(width: host.size.width, height: host.size.height)
    }
}

// Use the SDK's real glass positioning policy with deterministic raster artwork.
private struct GlassPlacementProbe: BannerPresentable {
    var position: BannerPosition
    var bannerProperties: BannerProperties {
        var properties = GlassBanner(title: "Centered", position: position, duration: .infinity)
            .bannerProperties
        properties.showAnimation = nil
        return properties
    }

    func makeContent() -> some View {
        Color.red.frame(width: 80, height: 32)
    }
}

extension PresentationSemanticsTests {
    func testGlassCentersInItsHostWithoutChangingExplicitCornerPlacement() async throws {
        for rtl in [false, true] {
            for width: CGFloat in [240, 720] {
                for position: BannerPosition in [.topCenter, .topTrailing] {
                    let manager = BannerManager<GlassPlacementProbe>()
                    manager.enqueue(GlassPlacementProbe(position: position))
                    host(Color.clear.bannerOverlay(manager)
                        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight),
                         width: width, height: 240)
                    try await Task.sleep(for: .milliseconds(140))
                    let frame = try XCTUnwrap(capture("glass-center-\(position)-\(width)-\(rtl)"))
                    XCTAssertEqual(frame.width, 80, accuracy: 1)
                    XCTAssertEqual(frame.minY, 20, accuracy: 1)
                    if position == .topCenter {
                        XCTAssertEqual(frame.midX, width / 2, accuracy: 1)
                    } else {
                        XCTAssertEqual(rtl ? frame.minX : width - frame.maxX, 20, accuracy: 1)
                    }
                    manager.clear()
                }
            }
        }
    }

    private var quadrantPositions: [BannerPosition] {
        [.topLeading, .topCenter, .topTrailing, .bottomLeading, .bottomCenter, .bottomTrailing]
    }
    private func assertQuadrant(_ pixels: CGRect, position: BannerPosition, rtl: Bool,
                                host: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        let leading = position != .topTrailing && position != .bottomTrailing
        let left = leading != rtl
        XCTAssertGreaterThanOrEqual(pixels.minX, left ? host.minX : host.midX, file: file, line: line)
        XCTAssertLessThanOrEqual(pixels.maxX, left ? host.midX : host.maxX, file: file, line: line)
        XCTAssertGreaterThanOrEqual(pixels.minY, position.isUpper ? host.minY : host.midY, file: file, line: line)
        XCTAssertLessThanOrEqual(pixels.maxY, position.isUpper ? host.midY : host.maxY, file: file, line: line)
    }
    func testEveryPositionStaysInsideItsQuadrant() async throws {
        for size in [CGSize(width: 240, height: 120), CGSize(width: 360, height: 300), CGSize(width: 800, height: 600)] {
            for rtl in [false, true] {
                for queued in [false, true] {
                    for position in quadrantPositions {
                        let banner = QuadrantBanner(position: position)
                        let manager = BannerManager<QuadrantBanner>()
                        manager.enqueue(banner)
                        host(Group {
                            if queued { Color.clear.bannerOverlay(manager) }
                            else { BannerView(banner: banner) }
                        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight),
                             width: size.width, height: size.height)
                        try await Task.sleep(for: .milliseconds(100))
                        let pixels = try XCTUnwrap(capture("quadrant-\(size)-\(position)-\(rtl)-\(queued)"))
                        assertQuadrant(pixels, position: position, rtl: rtl, host: CGRect(origin: .zero, size: size))
                        XCTAssertEqual(pixels.width, min(560, size.width / 2 - 2 * min(20, size.width / 10)), accuracy: 1)
                        XCTAssertEqual(pixels.height, size.height / 2 - 2 * min(20, size.height / 10), accuracy: 1)
                        manager.clear()
                    }
                }
            }
        }
    }
    func testOnlyBottomTrailingPileCanCrossHeightMidpoint() async throws {
        for rtl in [false, true] {
            for position: BannerPosition in [.bottomLeading, .bottomCenter, .bottomTrailing] {
                let manager = BannerManager<QuadrantBanner>(stackGap: 16)
                manager.enqueue(QuadrantBanner(position: position, stacks: true, height: 90))
                manager.enqueue(QuadrantBanner(position: position, key: 1, stacks: true, height: 90))
                host(Color.clear.bannerOverlay(manager).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
                try await Task.sleep(for: .milliseconds(200))
                let upper = try XCTUnwrap(capture("quadrant-pile-\(position)-\(rtl)", blue: true))
                let left = (position != .bottomTrailing) != rtl
                let allocation: CGFloat = position == .bottomTrailing ? 240 : 180
                if left { XCTAssertLessThanOrEqual(upper.maxX, allocation) }
                else { XCTAssertGreaterThanOrEqual(upper.minX, 360 - allocation) }
                if position == .bottomTrailing {
                    XCTAssertEqual(upper.width, 200, accuracy: 1)
                }
                if position == .bottomTrailing { XCTAssertLessThan(upper.minY, 150) }
                else { XCTAssertGreaterThanOrEqual(upper.minY, 150) }
                manager.clear()
            }
            host(BannerView(banner: QuadrantBanner(position: .bottomTrailing))
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
            try await Task.sleep(for: .milliseconds(100))
            assertQuadrant(try XCTUnwrap(capture("quadrant-bottom-single-\(rtl)")), position: .bottomTrailing,
                           rtl: rtl, host: CGRect(x: 0, y: 0, width: 360, height: 300))
        }
    }
    func testQuadrantsContainInwardVerticalTransitions() async throws {
        for rtl in [false, true] {
            for position in quadrantPositions {
                let manager = BannerManager<QuadrantBanner>()
                manager.enqueue(QuadrantBanner(position: position, animated: true))
                host(Color.clear.bannerOverlay(manager).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
                let start = ContinuousClock.now
                var visible = 0
                for time in [0.15, 0.4, 0.8, 1.4, 1.65] {
                    try await Task.sleep(until: start.advanced(by: .seconds(time)), clock: .continuous)
                    if let pixels = try capture("quadrant-motion-\(position)-\(rtl)-\(time)") {
                        visible += 1
                        assertQuadrant(pixels, position: position, rtl: rtl,
                                       host: CGRect(x: 0, y: 0, width: 360, height: 300))
                    }
                }
                XCTAssertGreaterThanOrEqual(visible, 2)
                manager.clear()
            }
        }
    }
    func testQuadrantBoundsFollowWidthAndHeightResizingWithoutRemounting() async throws {
        let geometry = QuadrantHostSize()
        host(ResizingQuadrants(host: geometry), width: 800, height: 600)
        for size in [CGSize(width: 240, height: 120), CGSize(width: 800, height: 600),
                     CGSize(width: 360, height: 300), CGSize(width: 120, height: 80), CGSize(width: 800, height: 600)] {
            geometry.size = size
            try await Task.sleep(for: .milliseconds(200))
            let bounds = CGRect(x: (800 - size.width) / 2, y: (600 - size.height) / 2,
                                width: size.width, height: size.height)
            assertQuadrant(try XCTUnwrap(capture("quadrant-resize-upper-\(size)")),
                           position: .topLeading, rtl: false, host: bounds)
            assertQuadrant(try XCTUnwrap(capture("quadrant-resize-lower-\(size)", blue: true)),
                           position: .bottomTrailing, rtl: false, host: bounds)
        }
    }
}
