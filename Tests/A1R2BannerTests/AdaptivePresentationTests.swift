import XCTest
import SwiftUI
import A1R2Banner

/// Resistant content must respect the width allocated to its anchor.
private struct HostBoundedBanner: BannerPresentable {
    var key: Int
    var position: BannerPosition
    var contentWidth: CGFloat = 900
    var scale: CGFloat? = 1
    var bannerProperties: BannerProperties {
        BannerProperties(frame: .zero, duration: .infinity, position: position,
                         showAnimation: nil, renderScale: scale)
    }
    func makeContent() -> some View {
        Rectangle().fill(key == 0 ? Color(red: 1, green: 0, blue: 0) : Color(red: 0, green: 0, blue: 1))
            .frame(width: contentWidth, height: key == 0 ? 120 : 40)
    }
}

@MainActor
private final class CornerHostSize: ObservableObject {
    @Published var width: CGFloat = 240
}
private struct ResizingTopCorners: View {
    @ObservedObject var size: CornerHostSize
    var body: some View {
        ZStack {
            BannerView(banner: HostBoundedBanner(key: 0, position: .topLeading))
            BannerView(banner: HostBoundedBanner(key: 1, position: .topTrailing))
        }.frame(width: size.width, height: 300)
    }
}

extension PresentationSemanticsTests {
    func testTopCornersUseHalfHostAndOtherAnchorsUseFullHost() async throws {
        for scale: CGFloat? in [nil, 1] {
            for position: BannerPosition in [.topLeading, .topCenter, .topTrailing, .bottomLeading, .bottomCenter, .bottomTrailing] {
                host(BannerView(banner: HostBoundedBanner(key: 0, position: position, scale: scale)))
                try await Task.sleep(for: .milliseconds(350))
                let frame = try XCTUnwrap(capture("host-width-position-\(position)"))
                let corner = position == .topLeading || position == .topTrailing
                XCTAssertEqual(frame.width, corner ? 140 : 320, accuracy: 1)
                if position == .topLeading { XCTAssertLessThanOrEqual(frame.maxX, 180) }
                if position == .topTrailing { XCTAssertGreaterThanOrEqual(frame.minX, 180) }
                XCTAssertGreaterThanOrEqual(frame.minX, 20 - 1)
                XCTAssertLessThanOrEqual(frame.maxX, 340 + 1)
                if position == .topLeading || position == .topCenter || position == .topTrailing {
                    XCTAssertEqual(frame.minY, 20, accuracy: 1)
                } else {
                    XCTAssertEqual(frame.maxY, 280, accuracy: 1)
                }
            }
        }
    }


    func testWideTopCornersStayOnTheirOwnSidesInBothLayoutDirections() async throws {
        for width: CGFloat in [120, 240, 360, 800, 1920] {
            for rtl in [false, true] {
                for queued in [false, true] {
                    let left = HostBoundedBanner(key: 0, position: .topLeading)
                    let right = HostBoundedBanner(key: 1, position: .topTrailing)
                    let manager = BannerManager<HostBoundedBanner>()
                    manager.enqueue(right)
                    host(Group {
                        if queued { Color.clear.bannerOverlay(manager) }
                        else { BannerView(banner: right) }
                    }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight), width: width)
                    try await Task.sleep(for: .milliseconds(150))
                    let alone = try XCTUnwrap(capture("corner-alone", blue: true))
                    manager.enqueue(left)
                    if !queued {
                        host(ZStack {
                            BannerView(banner: left)
                            BannerView(banner: right)
                        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight), width: width)
                    }
                    try await Task.sleep(for: .milliseconds(150))
                    let leading = try XCTUnwrap(capture("corner-leading"))
                    let trailing = try XCTUnwrap(capture("corner-trailing", blue: true))
                    XCTAssertLessThanOrEqual(leading.width, width / 2 + 1)
                    XCTAssertLessThanOrEqual(trailing.width, width / 2 + 1)
                    XCTAssertEqual(leading.minY, trailing.minY, accuracy: 1)
                    XCTAssertEqual(trailing.minY, alone.minY, accuracy: 1)
                    XCTAssertEqual(trailing.minX, alone.minX, accuracy: 1)
                    if rtl {
                        XCTAssertGreaterThanOrEqual(leading.minX, width / 2 - 1)
                        XCTAssertLessThanOrEqual(trailing.maxX, width / 2 + 1)
                    } else {
                        XCTAssertLessThanOrEqual(leading.maxX, width / 2 + 1)
                        XCTAssertGreaterThanOrEqual(trailing.minX, width / 2 - 1)
                    }
                    manager.clear()
                }
            }
        }
    }

    func testTopCornersRecomputeHalfWidthsInTheSameMountedHost() async throws {
        let size = CornerHostSize()
        host(ResizingTopCorners(size: size), width: 1920)
        for width: CGFloat in [240, 800, 360, 1920, 120, 800, 240] {
            size.width = width
            try await Task.sleep(for: .milliseconds(250))
            let leading = try XCTUnwrap(capture("resizing-leading-\(width)"))
            let trailing = try XCTUnwrap(capture("resizing-trailing-\(width)", blue: true))
            let expectedWidth = min(560, width / 2 - 2 * min(20, width / 10))
            XCTAssertEqual(leading.width, expectedWidth, accuracy: 1)
            XCTAssertEqual(trailing.width, expectedWidth, accuracy: 1)
            XCTAssertLessThanOrEqual(leading.maxX, 960 + 1)
            XCTAssertGreaterThanOrEqual(trailing.minX, 960 - 1)
            XCTAssertLessThanOrEqual(leading.maxX, trailing.minX + 1)
            XCTAssertEqual(trailing.maxX - leading.minX,
                           width - 2 * min(20, width / 10), accuracy: 1)
            XCTAssertEqual(leading.minY, trailing.minY, accuracy: 1)
            XCTAssertEqual(leading.minY, 20, accuracy: 1)
        }
    }

    func testDifferentTopAnchorsDoNotReserveRows() async throws {
        let manager = BannerManager<HostBoundedBanner>()
        manager.enqueue(HostBoundedBanner(key: 1, position: .topTrailing, contentWidth: 80))
        host(Color.clear.bannerOverlay(manager))
        try await Task.sleep(for: .milliseconds(350))
        let alone = try XCTUnwrap(capture("independent-title-alone", blue: true))
        manager.enqueue(HostBoundedBanner(key: 0, position: .topLeading, contentWidth: 120))
        try await Task.sleep(for: .milliseconds(350))
        let left = try XCTUnwrap(capture("independent-leading"))
        let right = try XCTUnwrap(capture("independent-trailing", blue: true))
        XCTAssertEqual(left.width, 120, accuracy: 1)
        XCTAssertEqual(right.width, 80, accuracy: 1)
        XCTAssertEqual(right.minX, alone.minX, accuracy: 1)
        XCTAssertEqual(right.minY, alone.minY, accuracy: 1)
        XCTAssertEqual(left.minY, right.minY, accuracy: 1)
        manager.clear()
    }
}
