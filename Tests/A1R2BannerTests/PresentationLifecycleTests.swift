import XCTest
import SwiftUI
import A1R2Banner
#if os(macOS)
import AppKit
private typealias LifeNativeView = NSView
#else
import UIKit
private typealias LifeNativeView = UIView
#endif

@MainActor private enum LifeObservations {
    static var views: [Int: LifeNativeView] = [:]
    static var events: [String] = []
    static var mounted: ContinuousClock.Instant?
}
private struct LifeProbe: View {
    var key: Int
    var body: some View { LifeRepresentable(key: key) }
}
#if os(macOS)
private struct LifeRepresentable: NSViewRepresentable {
    var key: Int
    func makeNSView(context: Context) -> NSView {
        let view = NSView(); LifeObservations.views[key] = view; return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}
#else
private struct LifeRepresentable: UIViewRepresentable {
    var key: Int
    func makeUIView(context: Context) -> UIView {
        let view = UIView(); view.isUserInteractionEnabled = false
        LifeObservations.views[key] = view; return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}
#endif
private struct LifeBanner: BannerPresentable {
    var key = 0
    var position: BannerPosition = .bottomTrailing
    var edge: Edge = .trailing
    var width: CGFloat = 80
    var stacks = false
    var duration: Double = .infinity
    var animation: Animation = .easeInOut(duration: 0.5)
    var bannerProperties: BannerProperties {
        BannerProperties(frame: CGSize(width: width, height: 40), duration: duration,
                         position: position, showAnimation: animation, showFrom: edge,
                         renderScale: 1, stacks: stacks)
    }
    func makeContent() -> some View {
        Rectangle().fill(Color(red: key == 0 ? 1 : 0, green: key == 1 ? 1 : 0, blue: key == 2 ? 1 : 0))
            .frame(width: width, height: 40).background(LifeProbe(key: key))
            .onAppear { LifeObservations.mounted = .now; LifeObservations.events.append("appear-\(key)-\(ProcessInfo.processInfo.systemUptime)") }
            .onDisappear { LifeObservations.events.append("disappear-\(key)-\(ProcessInfo.processInfo.systemUptime)") }
    }
}

/// Portable runtime observations: raster trajectory/opacity, native hierarchy,
/// model membership and allocation. No copied layout or animation calculation.
/// Short caller curves are dilated fourfold identically in every revision to
/// retain observable samples despite compositor scheduling. Model grace stays
/// unchanged; the separate long-exit control uses its real 1.2-second curve.
@MainActor final class PresentationLifecycleTests: XCTestCase {
    #if os(macOS)
    private var window: NSWindow?
    #else
    private var window: UIWindow?
    private var renderedRoot: UIView?
    #endif
    override func tearDown() async throws {
        #if os(macOS)
        window?.orderOut(nil); window?.contentView = nil
        #else
        window?.isHidden = true; window?.rootViewController = nil; renderedRoot = nil
        #endif
        window = nil; LifeObservations.views = [:]; LifeObservations.events = []
        try await super.tearDown()
    }
    func host<V: View>(_ view: V, width: CGFloat = 360) {
        #if os(macOS)
        _ = NSApplication.shared
        window?.orderOut(nil)
        let root = NSHostingView(rootView: Color.black.overlay { view }.frame(width: width, height: 300))
        root.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = root
        self.window = window
        window.orderFrontRegardless()
        root.layoutSubtreeIfNeeded()
        #else
        window?.isHidden = true
        let controller = UIViewController()
        let hosting = UIHostingController(rootView: viewCanvas(view, width: width).ignoresSafeArea())
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = controller
        self.window = window
        window.makeKeyAndVisible()
        controller.addChild(hosting)
        controller.view.addSubview(hosting.view)
        hosting.view.bounds = CGRect(x: 0, y: 0, width: width, height: 300)
        hosting.view.layer.anchorPoint = .zero
        hosting.view.layer.position = .zero
        // Virtualize wide test hosts entirely inside the native window. UIKit
        // throttles offscreen composition, so resizing a window or letting the
        // tested region extend beyond it is not a valid animation-clock fixture.
        let viewportScale = min(1, controller.view.bounds.width / max(1, width), controller.view.bounds.height / 300)
        hosting.view.transform = CGAffineTransform(scaleX: viewportScale, y: viewportScale)
        hosting.didMove(toParent: controller)
        hosting.view.layoutIfNeeded()
        renderedRoot = hosting.view
        #endif
    }

    private func viewCanvas<V: View>(_ view: V, width: CGFloat) -> some View {
        Color.black.overlay { view }.frame(width: width, height: 300)
    }

    private func rectValues(_ rect: CGRect) -> [String: CGFloat] {
        ["x": rect.minX, "y": rect.minY, "width": rect.width, "height": rect.height]
    }
    private func sample(_ scenario: String, time: Double, actualTime: Double? = nil, model: [Int]) throws -> [Int: CGRect] {
        let image: CGImage
        #if os(macOS)
        let root = try XCTUnwrap(window?.contentView)
        root.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(root.bitmapImageRepForCachingDisplay(in: root.bounds))
        root.cacheDisplay(in: root.bounds, to: bitmap)
        image = try XCTUnwrap(bitmap.cgImage)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        #else
        let root = try XCTUnwrap(renderedRoot)
        root.layoutIfNeeded()
        let raster = UIGraphicsImageRenderer(size: root.bounds.size).image { _ in
            root.drawHierarchy(in: root.bounds, afterScreenUpdates: false)
        }
        image = try XCTUnwrap(raster.cgImage)
        let png = try XCTUnwrap(raster.pngData())
        #endif
        let scale = CGFloat(image.width) / root.bounds.width
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: image.width, height: image.height,
                      bitsPerComponent: 8, bytesPerRow: image.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                .draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        var visible: [Int: CGRect] = [:]
        var rows: [String: Any] = [:]
        var minXs = [Int](repeating: image.width, count: 3)
        var minYs = [Int](repeating: image.height, count: 3)
        var maxXs = [Int](repeating: -1, count: 3)
        var maxYs = [Int](repeating: -1, count: 3)
        var peaks = [Int](repeating: 0, count: 3)
        for y in 0..<image.height { for x in 0..<image.width {
            let i = (y * image.width + x) * 4
            let r = Int(bytes[i]), g = Int(bytes[i+1]), b = Int(bytes[i+2])
            let key: Int
            if r > 20 && r * 5 > g * 6 && r > b * 2 { key = 0 }
            else if g > 20 && g > r * 2 && g > b * 2 { key = 1 }
            else if b > 20 && b > r * 2 && b > g * 2 { key = 2 }
            else { continue }
            minXs[key] = min(minXs[key], x); maxXs[key] = max(maxXs[key], x)
            minYs[key] = min(minYs[key], y); maxYs[key] = max(maxYs[key], y)
            peaks[key] = max(peaks[key], max(r, max(g, b)))
        } }
        for key in 0..<3 {
            let minX = minXs[key], maxX = maxXs[key], minY = minYs[key], maxY = maxYs[key], peak = peaks[key]
            var row: [String: Any] = ["model": model.contains(key), "pixelOpacityEstimate": Double(peak) / 255]
            if maxX >= 0 {
                let rect = CGRect(x: CGFloat(minX) / scale, y: CGFloat(minY) / scale,
                                  width: CGFloat(maxX-minX+1) / scale, height: CGFloat(maxY-minY+1) / scale)
                visible[key] = rect; row["visible"] = rectValues(rect)
                row["hostIntersection"] = rectValues(rect.intersection(root.bounds))
            }
            if let view = LifeObservations.views[key] {
                row["nativeInHierarchy"] = view.window != nil
                if view.window != nil { row["allocation"] = rectValues(view.convert(view.bounds, to: root)) }
            } else { row["nativeInHierarchy"] = false }
            rows[String(key)] = row
        }
        let data = try JSONSerialization.data(withJSONObject: ["scenario": scenario, "time": time, "actualTime": actualTime ?? time,
            "banners": rows, "events": LifeObservations.events], options: [.sortedKeys])
        do {
            let folder = ProcessInfo.processInfo.environment["A1R2_LIFECYCLE_OUTPUT"].map { URL(fileURLWithPath: $0) }
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("A1R2LifecycleFrames")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let name = "\(scenario)-\(Int(time * 1000))"
            try data.write(to: folder.appendingPathComponent(name + ".json"), options: .atomic)
            try png.write(to: folder.appendingPathComponent(name + ".png"), options: .atomic)
        }
        print("LIFECYCLE " + String(decoding: data, as: UTF8.self))
        return visible
    }
    private func runRemoval(_ scenario: String, position: BannerPosition, edge: Edge,
                            timed: Bool = false, spring: Bool = false, removeIndex: Int? = nil, longExit: Bool = false) async throws {
        LifeObservations.views = [:]; LifeObservations.events = []; LifeObservations.mounted = nil
        let manager = BannerManager<LifeBanner>(stackGap: 7)
        let displayDuration: Double = longExit ? 2.4 : 4.4
        let curve: Animation = longExit ? .linear(duration: 1.2) : (spring ? Animation.spring(response: 0.5, dampingFraction: 0.6) : .easeInOut(duration: 0.5)).speed(0.25)
        let count = removeIndex == nil ? 1 : 3
        for index in 0..<count {
            manager.enqueue(LifeBanner(key: index, position: position, edge: edge, stacks: count > 1,
                                       duration: timed && index == (removeIndex ?? 0) ? displayDuration : .infinity, animation: curve))
        }
        host(Color.clear.bannerOverlay(manager))
        try await Task.sleep(for: .milliseconds(longExit ? 1400 : 3200))
        let baseline = try sample(scenario, time: -0.6, model: manager.items.map { $0.banner.key })
        let target = removeIndex ?? 0
        let rest = try XCTUnwrap(baseline[target])
        let start: ContinuousClock.Instant
        if timed {
            start = try XCTUnwrap(LifeObservations.mounted).advanced(by: .seconds(displayDuration))
        } else {
            start = .now
            manager.dismiss(id: manager.items[target].id)
        }
        var samples: [CGRect] = []
        var snapshots: [[Int: CGRect]] = []
        var postModelRemoval: [CGRect] = []
        var modelPresence: [Bool] = []
        for time in [0.0, 0.05, 0.10, 0.20, 0.40, 0.50, 0.65, 1.0, 1.6, 2.4, 3.2, 4.0] {
            try await Task.sleep(until: start.advanced(by: .seconds(time)), clock: .continuous)
            let elapsed = start.duration(to: .now)
            let actual = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            print("SAMPLE requested=\(time) actual=\(actual)")
            let frame = try sample(scenario, time: time, actualTime: actual, model: manager.items.map { $0.banner.key })
            snapshots.append(frame)
            modelPresence.append(manager.items.contains { $0.banner.key == target })
            if let targetFrame = frame[target] {
                samples.append(targetFrame)
                if !manager.items.contains(where: { $0.banner.key == target }) { postModelRemoval.append(targetFrame) }
            }
        }
        let horizontal = edge == .leading || edge == .trailing
        let displacement = samples.map { horizontal ? $0.midX - rest.midX : $0.midY - rest.midY }
        let direction: CGFloat = edge == .leading || edge == .top ? -1 : 1
        if timed {
            XCTAssertTrue(displacement.contains { $0 * direction > 3 }, "\(scenario): removal must visibly travel, not merely disappear/fade")
            XCTAssertTrue(samples.contains { frame in
                switch edge {
                case .leading: return frame.minX < rest.minX - 3
                case .trailing: return frame.maxX > rest.maxX + 3
                case .top: return frame.minY < rest.minY - 3
                case .bottom: return frame.maxY > rest.maxY + 3
                }
            }, "moving body must escape its resting rectangle before host clipping")
        }
        XCTAssertNil(snapshots.last?[target], "completed exit must retire drawing")
        if timed, let index = removeIndex, index < 2 {
            let survivor = index + 1
            let initialY = try XCTUnwrap(baseline[survivor]).minY
            let finalY = try XCTUnwrap(snapshots.last?[survivor]).minY
            XCTAssertEqual(finalY - initialY, 47, accuracy: 2)
            for (sample, exists) in zip(snapshots, modelPresence) where exists {
                XCTAssertEqual(try XCTUnwrap(sample[survivor]).minY, initialY, accuracy: 2,
                               "the outgoing model still reserves its allocation")
            }
            XCTAssertTrue(snapshots.contains { snapshot in
                guard let y = snapshot[survivor]?.minY else { return false }
                return y > initialY + 2 && y < finalY - 2
            }, "survivors must visibly animate into the gap, not jump at model removal")
        }
        if longExit {
            XCTAssertGreaterThanOrEqual(postModelRemoval.count, 2, "native exit must survive model removal")
            if let first = postModelRemoval.first, let last = postModelRemoval.last {
                XCTAssertGreaterThan(first.minX - last.minX, 10, "exit must keep travelling after model removal, not freeze and fade")
            }
        }
        manager.clear()
    }
    func testWideBottomTrailingSpringDoesNotClipAtInnerEdge() async throws {
        for rtl in [false, true] {
            let manager = BannerManager<LifeBanner>()
            host(Color.clear.bannerOverlay(manager)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight), width: 720)
            try await Task.sleep(for: .milliseconds(100))
            let start = ContinuousClock.now
            manager.enqueue(LifeBanner(width: 720, stacks: true,
                                       animation: .spring(response: 0.5, dampingFraction: 0.6).speed(0.25)))
            var frames: [CGRect] = []
            for ms in [250, 400, 500, 600, 680, 760, 840, 950, 1120, 1300, 4000] {
                try await Task.sleep(until: start.advanced(by: .milliseconds(ms)), clock: .continuous)
                if let frame = try sample("wide-pile-entry-\(rtl)", time: Double(ms) / 1000, model: [0])[0] {
                    frames.append(frame)
                }
            }
            let rest = try XCTUnwrap(frames.last)
            XCTAssertEqual(rest.width, 440, accuracy: 1)
            XCTAssertTrue(frames.contains {
                $0.width < rest.width - 5 && (rtl ? $0.minX < 1 : $0.maxX > 719)
            },
                          "Insertion still slides in from the screen edge")
            for frame in frames {
                let innerEdge = rtl ? frame.maxX : frame.minX
                let restingInnerEdge = rtl ? rest.maxX : rest.minX
                XCTAssertGreaterThanOrEqual(rtl ? restingInnerEdge - innerEdge : innerEdge - restingInnerEdge, -1,
                    "The spring mustn't pull a full-width row into the inner boundary")
            }
            manager.clear()
        }
    }

    func testExitAnimationSurvivesModelGrace() async throws {
        try await runRemoval("past-model-grace", position: .topTrailing, edge: .leading, timed: true, longExit: true)
    }
    func testTimedTopLeadingExit() async throws {
        try await runRemoval("timed-topLeading", position: .topLeading, edge: .leading, timed: true)
    }
    func testTimedErrorSpringExit() async throws {
        try await runRemoval("timed-error", position: .bottomTrailing, edge: .trailing, timed: true, spring: true)
    }
    func testEarlyTopLeadingExit() async throws {
        try await runRemoval("early-topLeading", position: .topLeading, edge: .leading)
    }
    func testEarlyErrorSpringExit() async throws {
        try await runRemoval("early-error", position: .bottomTrailing, edge: .trailing, spring: true)
    }
    func testUnpileNewestMiddleOldest() async throws {
        for index in [2, 1, 0] {
            try await runRemoval("unpile-\(index)", position: .bottomTrailing, edge: .trailing,
                                 timed: true, spring: true, removeIndex: index)
        }
    }
    func testTimedSpringTravelAcrossHost() async throws {
        try await runRemoval("cross-host-spring", position: .topTrailing, edge: .leading, timed: true, spring: true)
    }
    func testOriginalErrorContentAtNativeAndExplicitScale() async throws {
        for scale: CGFloat? in [nil, 0.5] {
            LifeObservations.views = [:]
            host(BannerView(banner: LifeErrorContent(scale: scale)))
            try await Task.sleep(for: .milliseconds(900))
            let frames = try sample("error-size-\(scale == nil ? "nil" : "half")", time: 0, model: [0])
            XCTAssertNotNil(frames[0])
        }
    }

}

/// Original app font, localized English slow-loading text, padding and orange
/// slow-error background. No app sources or typography are changed.
private struct LifeErrorContent: BannerPresentable {
    var scale: CGFloat?
    var bannerProperties: BannerProperties {
        BannerProperties(frame: .zero, duration: .infinity, position: .bottomTrailing,
                         cornerRadius: 25, fillColor: .red, opacity: 0.9,
                         showAnimation: .spring(response: 0.5, dampingFraction: 0.6),
                         showFrom: .trailing, renderScale: scale)
    }
    func makeContent() -> some View {
        Text("Slow loading. 😴").font(.system(size: 26)).lineLimit(4).truncationMode(.tail)
            .multilineTextAlignment(.center).padding(20).foregroundStyle(.white)
            .background(Color.orange.opacity(0.9), in: RoundedRectangle(cornerRadius: 25))
            .background(LifeProbe(key: 0))
    }
}
