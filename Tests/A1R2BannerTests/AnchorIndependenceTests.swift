import XCTest
import SwiftUI
import A1R2Banner
#if os(macOS)
import AppKit

@MainActor
private enum AnchorFrames {
    static var views: [String: NSView] = [:]
}
private struct AnchorProbe: NSViewRepresentable {
    var key: String
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        AnchorFrames.views[key] = view
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
private struct AnchorBanner: BannerPresentable {
    var position: BannerPosition
    var key: Int
    var height: CGFloat
    var flexible = false
    var bannerProperties: BannerProperties {
        BannerProperties(frame: CGSize(width: 0, height: height), duration: .infinity,
                         position: position, showAnimation: nil, renderScale: 1)
    }
    func makeContent() -> some View {
        Rectangle().fill(.red)
            .frame(width: flexible ? nil : 80).frame(maxHeight: height)
            .background(AnchorProbe(key: "b\(key)"))
    }
}

/// Public-API fixtures copied unchanged into each historical revision. These
/// measure resting content in a finite host, independently of animation timing.
@MainActor
final class AnchorIndependenceTests: XCTestCase {
    private var window: NSWindow?
    override func tearDown() async throws {
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
        AnchorFrames.views = [:]
        try await super.tearDown()
    }
    private func measure<V: View>(_ view: V, width: CGFloat = 800, settle: Int = 100) async -> [String: CGRect] {
        window?.orderOut(nil)
        window?.contentView = nil
        AnchorFrames.views = [:]
        _ = NSApplication.shared
        let root = NSHostingView(rootView: Color.black.overlay { view }.frame(width: width, height: 400))
        root.sizingOptions = []
        let next = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 400),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        next.contentView = root
        window = next
        next.orderFrontRegardless()
        root.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(settle))
        root.layoutSubtreeIfNeeded()
        return AnchorFrames.views.mapValues { $0.convert($0.bounds, to: root) }
    }
    private func log(_ scenario: String, width: CGFloat, frames: [String: CGRect], baseline: [String: CGRect] = [:]) throws {
        let rows = frames.mapValues { frame -> [String: CGFloat] in
            ["x": frame.minX, "y": frame.minY, "width": frame.width, "height": frame.height,
             "top": frame.minY, "bottom": frame.maxY, "centerX": frame.midX, "centerY": frame.midY]
        }
        var deltaY: [String: CGFloat] = [:]
        for (key, frame) in frames { if let alone = baseline[key] { deltaY[key] = frame.minY - alone.minY } }
        let data = try JSONSerialization.data(withJSONObject: ["scenario": scenario, "hostWidth": width,
                                                               "frames": rows, "deltaY": deltaY], options: [.sortedKeys])
        print("ANCHOR " + String(decoding: data, as: UTF8.self))
        if let output = ProcessInfo.processInfo.environment["A1R2_ANCHOR_OUTPUT"] {
            let folder = URL(fileURLWithPath: output)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent("\(scenario)-\(width).json"), options: .atomic)
        }
    }
    func testDifferentAnchorsRemainIndependent() async throws {
        let positions: [BannerPosition] = [.topLeading, .topCenter, .topTrailing, .bottomLeading, .bottomCenter, .bottomTrailing]
        for width: CGFloat in [360, 800] {
            for queued in [false, true] {
                let mode = queued ? "queue" : "direct"
                var baseline: [String: CGRect] = [:]
                for (index, position) in positions.enumerated() {
                    let banner = AnchorBanner(position: position, key: index, height: CGFloat(40 + (index % 3) * 50))
                    let manager = BannerManager<AnchorBanner>()
                    manager.enqueue(banner)
                    let frames = await measure(Group {
                        if queued { Color.clear.bannerOverlay(manager) }
                        else { BannerView(banner: banner) }
                    }, width: width)
                    baseline.merge(frames) { _, new in new }
                    try log("\(mode)-alone-\(position)", width: width, frames: frames)
                    manager.clear()
                }
                for indices in [[0,1], [0,2], [1,2], [0,1,2], [3,4], [3,5], [4,5], [3,4,5]] {
                    // Repeat with one deliberately much taller anchor.
                    for extra: CGFloat in [0, 100] {
                        let banners = indices.map { AnchorBanner(position: positions[$0], key: $0,
                            height: CGFloat(40 + ($0 % 3) * 50) + ($0 == indices.first ? extra : 0)) }
                        let manager = BannerManager<AnchorBanner>()
                        banners.forEach { manager.enqueue($0) }
                        let frames = await measure(Group {
                            if queued { Color.clear.bannerOverlay(manager) }
                            else { ZStack { ForEach(banners, id: \.key) { BannerView(banner: $0) } } }
                        }, width: width)
                        try log("\(mode)-\(indices)-extra\(extra)", width: width, frames: frames, baseline: baseline)
                        for index in indices {
                            let key = "b\(index)"
                            let current = try XCTUnwrap(frames[key])
                            let alone = try XCTUnwrap(baseline[key])
                            // A bottom banner's own height changes its top, not its bottom anchor.
                            let top = index < 3
                            XCTAssertEqual(top ? current.minY : current.maxY, top ? alone.minY : alone.maxY,
                                           accuracy: 0.5, "another anchor must not move \(positions[index])")
                            if index != indices.first || extra == 0 {
                                XCTAssertEqual(current.minY, alone.minY, accuracy: 0.5)
                            }
                        }
                        manager.clear()
                    }
                }
            }
        }
    }
    func testHistoricalHorizontalRegionMeasurements() async throws {
        for width: CGFloat in [240, 360, 800] {
            for paired in [false, true] {
                let frames = await measure(ZStack {
                    BannerView(banner: AnchorBanner(position: .topLeading, key: 0, height: 90, flexible: true))
                    if paired { BannerView(banner: AnchorBanner(position: .topTrailing, key: 1, height: 40)) }
                }, width: width)
                try log("horizontal-paired\(paired)", width: width, frames: frames)
                XCTAssertGreaterThan(try XCTUnwrap(frames["b0"]).width, 0)
                XCTAssertLessThanOrEqual(try XCTUnwrap(frames["b0"]).width, width)
            }
        }
    }
    func testActualPlayerChromeStructureReservesDetailsHeight() async throws {
        for width: CGFloat in [360, 800] {
            var alone: [String: CGRect] = [:]
            for details in [false, true] {
                let frames = await measure(VStack(alignment: .leading, spacing: 12) {
                    if details { AppDetailsContent().background(AnchorProbe(key: "details")) }
                    Color.clear.overlay {
                        BannerView(banner: AppTitleBanner())
                    }.background(AnchorProbe(key: "title-host"))
                }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading), width: width, settle: 700)
                try log("app-structural-details\(details)", width: width, frames: frames, baseline: alone)
                if !details { alone = frames }
                else {
                    let title = try XCTUnwrap(frames["title"])
                    let original = try XCTUnwrap(alone["title"])
                    let detail = try XCTUnwrap(frames["details"])
                    XCTAssertEqual(title.minY - original.minY, detail.height + 12, accuracy: 0.5,
                                   "the app's VStack reserves height before the SDK title host")
                }
            }
        }
    }
    func testCorrectedPlayerChromeKeepsBothCornersInOneHost() async throws {
        for width: CGFloat in [240, 360, 800, 1920] {
            var baseline: [String: CGRect] = [:]
            for details in [false, true] {
                let frames = await measure(VStack(alignment: .leading, spacing: 12) {
                    Color.clear.frame(height: 30) // reserved close-control row
                    Color.clear.overlay {
                        if details { BannerView(banner: AppDetailsBanner()) }
                        BannerView(banner: AppTitleBanner())
                    }.background(AnchorProbe(key: "title-host"))
                }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading),
                    width: width, settle: 700)
                if !details { baseline = frames; continue }
                let title = try XCTUnwrap(frames["title"])
                let original = try XCTUnwrap(baseline["title"])
                let detail = try XCTUnwrap(frames["details"])
                let host = try XCTUnwrap(frames["title-host"])
                XCTAssertEqual(host, try XCTUnwrap(baseline["title-host"]))
                XCTAssertEqual(title.minY, original.minY, accuracy: 0.5)
                XCTAssertEqual(detail.minY, title.minY, accuracy: 0.5)
                XCTAssertLessThanOrEqual(detail.maxX, host.midX + 0.5)
                XCTAssertGreaterThanOrEqual(title.minX, host.midX - 0.5)
                XCTAssertLessThanOrEqual(detail.width, host.width / 2 + 0.5)
                XCTAssertLessThanOrEqual(title.width, host.width / 2 + 0.5)
            }
        }
    }

    func testAppPairInSharedHostKeepsIndependentTopEdges() async throws {
        for width: CGFloat in [360, 800] {
            var alone: [String: CGRect] = [:]
            for details in [false, true] {
                let frames = await measure(ZStack {
                    if details { BannerView(banner: AppDetailsBanner()) }
                    BannerView(banner: AppTitleBanner())
                }, width: width, settle: 700)
                try log("app-shared-host-details\(details)", width: width, frames: frames, baseline: alone)
                if !details { alone = frames }
                else { XCTAssertEqual(try XCTUnwrap(frames["title"]).minY, try XCTUnwrap(alone["title"]).minY, accuracy: 0.5) }
            }
        }
    }
}

private struct AppDetailsContent: View {
    var body: some View {
        VStack(alignment: .leading) {
            Text("Group: Sample group")
            Text("Title: Sample channel")
            Text("URL: https://example.invalid/channel")
        }.padding().font(.caption).foregroundStyle(.white).lineLimit(1).truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.gray.opacity(0.9), in: RoundedRectangle(cornerRadius: 25))
    }
}
private struct AppDetailsBanner: BannerPresentable {
    var bannerProperties: BannerProperties {
        BannerProperties(frame: .zero, duration: 8, position: .topLeading, cornerRadius: 25,
                         fillColor: .gray, opacity: 0.9, showAnimation: .easeInOut(duration: 0.5), showFrom: .leading)
    }
    func makeContent() -> some View { AppDetailsContent().background(AnchorProbe(key: "details")) }
}
private struct AppTitleBanner: BannerPresentable {
    var bannerProperties: BannerProperties {
        BannerProperties(frame: .zero, duration: 4, position: .topTrailing, cornerRadius: 25,
                         fillColor: .blue, opacity: 0.9, showAnimation: .easeInOut(duration: 0.3), showFrom: .trailing)
    }
    func makeContent() -> some View {
        Text("Sample channel").multilineTextAlignment(.center).font(.system(size: 34))
            .lineLimit(3).truncationMode(.tail).padding(20).foregroundStyle(.white)
            .background(.blue.opacity(0.9), in: RoundedRectangle(cornerRadius: 25))
            .background(AnchorProbe(key: "title"))
    }
}
#endif
