import XCTest
import SwiftUI
import A1R2Banner
#if os(macOS)
import AppKit
private typealias HostDiagNativeView = NSView
#else
import UIKit
private typealias HostDiagNativeView = UIView
#endif

@MainActor private enum HostDiagObservations {
    static var views: [Int: HostDiagNativeView] = [:]
    static var events: [String] = []
    static var mounted: ContinuousClock.Instant?
}
private struct HostDiagProbe: View {
    var key: Int
    var body: some View { HostDiagRepresentable(key: key) }
}
#if os(macOS)
private struct HostDiagRepresentable: NSViewRepresentable {
    var key: Int
    func makeNSView(context: Context) -> NSView {
        let view = NSView(); HostDiagObservations.views[key] = view; HostDiagObservations.events.append("native-create-\(key)-\(ProcessInfo.processInfo.systemUptime)"); return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
    static func dismantleNSView(_ view: NSView, coordinator: ()) { HostDiagObservations.events.append("native-dismantle-\(ProcessInfo.processInfo.systemUptime)") }
}
#else
private struct HostDiagRepresentable: UIViewRepresentable {
    var key: Int
    func makeUIView(context: Context) -> UIView {
        let view = UIView(); view.isUserInteractionEnabled = false
        HostDiagObservations.views[key] = view; HostDiagObservations.events.append("native-create-\(key)-\(ProcessInfo.processInfo.systemUptime)"); return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
    static func dismantleUIView(_ view: UIView, coordinator: ()) { HostDiagObservations.events.append("native-dismantle-\(ProcessInfo.processInfo.systemUptime)") }
}
#endif
private struct HostDiagBanner: BannerPresentable {
    var key = 0
    var position: BannerPosition = .bottomTrailing
    var edge: Edge = .trailing
    var stacks = false
    var duration: Double = .infinity
    var animation: Animation = .easeInOut(duration: 0.5)
    var bannerProperties: BannerProperties {
        BannerProperties(frame: CGSize(width: 80, height: 40), duration: duration,
                         position: position, showAnimation: animation, showFrom: edge,
                         renderScale: 1, stacks: stacks)
    }
    func makeContent() -> some View {
        Rectangle().fill(Color(red: key == 0 ? 1 : 0, green: key == 1 ? 1 : 0, blue: key == 2 ? 1 : 0))
            .frame(width: 80, height: 40).background(HostDiagProbe(key: key))
            .onAppear { HostDiagObservations.mounted = .now; HostDiagObservations.events.append("appear-\(key)-\(ProcessInfo.processInfo.systemUptime)") }
            .onDisappear { HostDiagObservations.events.append("disappear-\(key)-\(ProcessInfo.processInfo.systemUptime)") }
    }
}

/// Observational hosted fixtures for queue replacement, value replacement and
/// disappearing/reidentified parents. Capture native attachment and lifecycle
/// events alongside pixels; compositor snapshots can lag native detachment.
/// Curves use their real caller duration. A passing baseline assertion is not
/// a claim that every scenario must provide an animated historical exit.
@MainActor final class HostLifecycleTests: XCTestCase {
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
        window = nil; HostDiagObservations.views = [:]; HostDiagObservations.events = []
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
            if let view = HostDiagObservations.views[key] {
                row["nativeInHierarchy"] = view.window != nil
                if view.window != nil { row["allocation"] = rectValues(view.convert(view.bounds, to: root)) }
            } else { row["nativeInHierarchy"] = false }
            rows[String(key)] = row
        }
        let data = try JSONSerialization.data(withJSONObject: ["scenario": scenario, "time": time, "actualTime": actualTime ?? time,
            "banners": rows, "events": HostDiagObservations.events], options: [.sortedKeys])
        do {
            let folder = ProcessInfo.processInfo.environment["A1R2_HOST_OUTPUT"].map { URL(fileURLWithPath: $0) }
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("A1R2HostFrames")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let name = "\(scenario)-\(Int(time * 1000))"
            try data.write(to: folder.appendingPathComponent(name + ".json"), options: .atomic)
            try png.write(to: folder.appendingPathComponent(name + ".png"), options: .atomic)
        }
        print("HOSTDIAG " + String(decoding: data, as: UTF8.self))
        return visible
    }

    func testHostBoundaryScenarios() async throws {
        for scenario in ["timer", "queue-replacement", "direct-value", "host-removal", "navigation", "overlay-removal", "view-removal", "parent-identity", "animated-host-removal"] {
            let state = HostDiagnosticState()
            HostDiagObservations.views = [:]; HostDiagObservations.events = []
            let duration: Double = scenario == "timer" ? 1.8 : .infinity
            state.manager.enqueue(HostDiagBanner(key: 0, position: .topLeading, edge: .leading, duration: duration))
            state.direct = scenario == "direct-value" || scenario == "view-removal"
            host(HostDiagnosticRoot(state: state))
            try await Task.sleep(for: .seconds(1.2))
            let baseline = try sample(scenario, time: -0.01, model: state.manager.items.map { $0.banner.key })
            XCTAssertNotNil(baseline[0], "baseline must render")
            let start: ContinuousClock.Instant
            if scenario == "timer" {
                start = try XCTUnwrap(HostDiagObservations.mounted).advanced(by: .seconds(duration))
            } else {
                start = .now
                HostDiagObservations.events.append("action-\(scenario)-\(ProcessInfo.processInfo.systemUptime)")
                switch scenario {
                case "queue-replacement": state.manager.enqueue(HostDiagBanner(key: 1, position: .topLeading, edge: .leading))
                case "direct-value": state.key = 1
                case "host-removal": state.hostVisible = false
                case "navigation": state.page = 1
                case "overlay-removal": state.sdkVisible = false
                case "view-removal": state.sdkVisible = false
                case "parent-identity": state.identity += 1
                case "animated-host-removal": withAnimation(.linear(duration: 1)) { state.hostVisible = false }
                default: break
                }
            }
            for target in (scenario == "animated-host-removal" ? [0.0, 0.05, 0.1, 0.2, 0.4, 0.65, 1.2, 1.8, 2.4] : [0.0, 0.05, 0.1, 0.2, 0.4, 0.65, 1.2]) {
                let elapsed = start.duration(to: .now)
                let wait = Duration.seconds(target) - elapsed
                if wait > .zero { try await Task.sleep(for: wait) }
                let elapsedNow = start.duration(to: .now)
                let actual = Double(elapsedNow.components.seconds) + Double(elapsedNow.components.attoseconds) / 1e18
                HostDiagObservations.events.append("state-host=\(state.hostVisible)-sdk=\(state.sdkVisible)-page=\(state.page)-identity=\(state.identity)-\(ProcessInfo.processInfo.systemUptime)")
                _ = try sample(scenario, time: target, actualTime: actual, model: state.manager.items.map { $0.banner.key })
            }
            state.manager.clear()
            #if os(macOS)
            window?.contentView = nil
            #else
            window?.rootViewController = nil
            #endif
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}

@MainActor private final class HostDiagnosticState: ObservableObject {
    let manager = BannerManager<HostDiagBanner>()
    @Published var hostVisible = true
    @Published var sdkVisible = true
    @Published var page = 0
    @Published var identity = 0
    @Published var key = 0
    var direct = false
}
private struct HostDiagnosticRoot: View {
    @ObservedObject var state: HostDiagnosticState
    var body: some View {
        ZStack {
            if state.hostVisible {
                if state.page == 0 {
                    sdkHost.id(state.identity)
                        .onAppear { HostDiagObservations.events.append("parent-appear-\(state.identity)-\(ProcessInfo.processInfo.systemUptime)") }
                        .onDisappear { HostDiagObservations.events.append("parent-disappear-\(state.identity)-\(ProcessInfo.processInfo.systemUptime)") }
                } else { Color.black }
            }
        }
    }
    @ViewBuilder var sdkHost: some View {
        if state.direct {
            Color.clear.overlay {
                if state.sdkVisible {
                    BannerView(banner: HostDiagBanner(key: state.key, position: .topLeading, edge: .leading))
                        .onAppear { HostDiagObservations.events.append("sdk-host-appear-\(ProcessInfo.processInfo.systemUptime)") }
                        .onDisappear { HostDiagObservations.events.append("sdk-host-disappear-\(ProcessInfo.processInfo.systemUptime)") }
                }
            }
        } else {
            Color.clear.overlay {
                if state.sdkVisible {
                    Color.clear.bannerOverlay(state.manager)
                        .onAppear { HostDiagObservations.events.append("sdk-host-appear-\(ProcessInfo.processInfo.systemUptime)") }
                        .onDisappear { HostDiagObservations.events.append("sdk-host-disappear-\(ProcessInfo.processInfo.systemUptime)") }
                }
            }
        }
    }
}
