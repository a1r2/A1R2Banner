import XCTest
import SwiftUI
#if os(iOS)
import UIKit
#endif
@testable import A1R2Banner

final class BannerSizingTests: XCTestCase {
    func testPileTextFallbackForBlankAndIllegiblyLongContent() {
        let fallback = "An error occurred. Please try again."
        for input in ["", " \n\t", "\u{200B}\u{FEFF}", "\u{0000}", String(repeating: "Long failure details ", count: 500)] {
            XCTAssertEqual(BannerPileTextContent.displayText(input, fallback: fallback, width: 400, fontSize: 26), fallback)
        }
        for input in ["Source unavailable", "日本語", "العربية", "⚠️"] {
            XCTAssertEqual(BannerPileTextContent.displayText(input, fallback: fallback, width: 400, fontSize: 26), input)
        }
    }

    func testOnlyBottomTrailingPilesUseTwoThirdsForMeasurementDrawingAndHits() throws {
        let host = ProposedViewSize(width: 1920, height: 1080)
        for position: BannerPosition in [.topLeading, .topCenter, .topTrailing, .bottomLeading, .bottomCenter, .bottomTrailing] {
            for stacks in [false, true] {
                let wide = position == .bottomTrailing && stacks
                let proposal = BannerSizing.proposal(host: host, at: position, stacks: stacks, relativeSize: nil)
                XCTAssertEqual(proposal.width, wide ? 1240 : 920)
                for direction: LayoutDirection in [.leftToRight, .rightToLeft] {
                    let bounds = BannerSizing.drawingBounds(CGRect(x: 10, y: 20, width: 1920, height: 1080),
                        at: position, direction: direction, stacks: stacks)
                    XCTAssertEqual(bounds.width, wide ? 1280 : 960)
                    XCTAssertGreaterThanOrEqual(bounds.minX, 10)
                    XCTAssertLessThanOrEqual(bounds.maxX, 1930)
                    if wide {
                        XCTAssertEqual(bounds.minX, direction == .leftToRight ? 650 : 10)
                        XCTAssertEqual(bounds.height, 1080)
                    }
                }
            }
        }
    }

    func testSharedViewportSeparatesSizingFromPlacementAndDefaultScale() throws {
        let viewport = CGSize(width: 956, height: 440)
        let target = BannerSizing.proposal(host: ProposedViewSize(width: 956, height: 300),
            at: .topTrailing, stacks: false, relativeSize: CGSize(width: 0.35, height: 0.15),
            referenceSize: CGSize(width: 380, height: 160), viewport: viewport)
        XCTAssertEqual(try XCTUnwrap(target.width), 154, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(target.height), 154 * 160 / 380, accuracy: 0.01)
        XCTAssertEqual(BannerSizing.renderScale(nil, viewport: viewport, referenceShortEdge: 1080),
                       440.0 / 1080, accuracy: 0.001)
        XCTAssertEqual(BannerSizing.renderScale(0.7, viewport: viewport, referenceShortEdge: 1080), 0.7)
        let tiny = BannerSizing.proposal(host: ProposedViewSize(width: 120, height: 80),
            at: .topTrailing, stacks: false, relativeSize: CGSize(width: 0.35, height: 0.15),
            referenceSize: CGSize(width: 380, height: 160), viewport: viewport)
        XCTAssertEqual(tiny.width, 36)
        XCTAssertEqual(try XCTUnwrap(tiny.height), 36 * 160 / 380, accuracy: 0.01)
    }

    func testRelativeProposalsRemainBoundedAndHandleInvalidFractions() throws {
        let host = ProposedViewSize(width: 1920, height: 1080)
        let relative = BannerSizing.proposal(host: host, at: .topTrailing, stacks: false,
            relativeSize: CGSize(width: 0.2, height: 0.15))
        XCTAssertEqual(relative.width, 216)
        XCTAssertEqual(relative.height, 162)
        for position in [BannerPosition.topLeading, .topTrailing, .bottomLeading, .bottomTrailing] {
            for fraction: CGFloat in [0, 0.2, 0.5, 1, 100, -1, .nan, .infinity] {
                let value = BannerSizing.proposal(host: host, at: position, stacks: false,
                    relativeSize: CGSize(width: fraction, height: fraction))
                XCTAssertLessThanOrEqual(try XCTUnwrap(value.width), 920)
                XCTAssertLessThanOrEqual(try XCTUnwrap(value.height), 500)
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(value.width), 0)
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(value.height), 0)
            }
        }
        let pile = BannerSizing.proposal(host: host, at: .bottomTrailing, stacks: true,
            relativeSize: CGSize(width: 0.2, height: 0.15), consumed: 1000)
        XCTAssertEqual(pile.height, 40)
    }

    func testFootprintAcrossArbitraryRegionsAndResizing() {
        for width: CGFloat in [0, 1, 12, 44, 120, 240, 360, 560, 800, 1920, 10000, 240, 1] {
            for height: CGFloat in [0, 1, 20, 80, 300, 1200] {
                for scale: CGFloat in [0.4, 0.5, 1, 2] {
                    let region = ProposedViewSize(width: width, height: height)
                    let limit = BannerSizing.limit(region, maximumWidth: 560)
                    let size = BannerSizing.footprint(CGSize(width: 900, height: 300), limit: limit, scale: scale)
                    XCTAssertTrue(size.width.isFinite && size.height.isFinite)
                    XCTAssertGreaterThanOrEqual(size.width, 0)
                    XCTAssertGreaterThanOrEqual(size.height, 0)
                    XCTAssertLessThanOrEqual(size.width, min(width, 560))
                    XCTAssertLessThanOrEqual(size.height, height)
                    XCTAssertEqual(size, BannerSizing.footprint(CGSize(width: 900, height: 300), limit: limit, scale: scale))
                }
            }
        }
    }

    func testUnspecifiedInfiniteAndInvalidInputs() {
        for value: CGFloat? in [nil, .infinity, -.infinity, .nan, -20] {
            let limit = BannerSizing.limit(ProposedViewSize(width: value, height: value), maximumWidth: .nan)
            XCTAssertTrue(limit.width.isFinite && limit.height.isFinite)
            XCTAssertGreaterThanOrEqual(limit.width, 0)
            XCTAssertGreaterThanOrEqual(limit.height, 0)
            XCTAssertLessThanOrEqual(limit.width, 560)
        }
        for value: CGFloat? in [nil, 0, -1, .nan, .infinity] {
            XCTAssertEqual(BannerSizing.scale(value), 1)
        }
        XCTAssertEqual(BannerSizing.scale(0.4), 0.4)
        for value: CGFloat in [0.00001, 0.005, 1000] {
            XCTAssertEqual(BannerSizing.scale(value), value, "explicit positive artwork scales must not silently become native size")
        }
    }

    @MainActor
    func testOriginalDefaultProportionsAndExplicitOverrides() {
        #if os(iOS)
        let expected: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 0.5 : 0.4
        #else
        let expected: CGFloat = 1
        #endif
        XCTAssertEqual(BannerSizing.renderScale(nil), expected)
        for explicit: CGFloat in [0.4, 0.5, 1, 2] {
            XCTAssertEqual(BannerSizing.renderScale(explicit), explicit)
        }
        XCTAssertEqual(BannerSizing.renderScale(GlassBanner(title: "Native").bannerProperties.renderScale), 1)
    }

    func testExplicitScaleHasMeasuredFootprint() {
        let limit = BannerSizing.limit(ProposedViewSize(width: 300, height: 100), maximumWidth: 560)
        XCTAssertEqual(BannerSizing.footprint(CGSize(width: 400, height: 100), limit: limit, scale: 0.5),
                       CGSize(width: 200, height: 50))
    }

    @MainActor
    func testForegroundDefaultsAndOverrides() {
        let properties = BannerProperties(frame: .zero, duration: 1, position: .topCenter)
        XCTAssertEqual(properties.textColor, .white)
        XCTAssertNil(properties.renderScale)
        XCTAssertEqual(properties.maximumWidth, 560)
        let legacyProperties: (CGSize, Double, BannerPosition, Double, Color, Double, Animation?, Edge, Color, CGFloat?, Font?, CGFloat?, Bool, String?) -> BannerProperties = BannerProperties.init
        XCTAssertEqual(legacyProperties(.zero, 1, .topCenter, 12, .clear, 1, nil, .top, .white, nil, nil, nil, false, nil).maximumWidth, 560)
        let legacyGlass: (String, String?, String?, Color, BannerPosition, TimeInterval) -> GlassBanner = GlassBanner.init
        XCTAssertEqual(legacyGlass("Legacy", nil, nil, .blue, .topCenter, 3).textColor, .white)
        XCTAssertEqual(BannerProperties(frame: .zero, duration: 1, position: .topCenter, maximumWidth: 240).maximumWidth, 240)
        XCTAssertEqual(GlassBanner(title: "Default").textColor, .white)
        XCTAssertEqual(GlassBanner(title: "Override", textColor: .orange).bannerProperties.textColor, .orange)
        XCTAssertEqual(BannerProperties(frame: .zero, duration: 1, position: .topCenter, textColor: .green).textColor, .green)
    }
}
