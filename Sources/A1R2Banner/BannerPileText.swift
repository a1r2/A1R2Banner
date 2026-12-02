// Copyright © 2026 Adriano Rossi Ramos / A1R2
//
// This file was created under the direction and creative control of the
// copyright holder, with assistance from AI tools (Claude/Prometheus/OpenClaw).
// Architectural decisions, requirements, and design are solely the work
// of the human author.
//
// All rights reserved.

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Opt-in text content for compact, evenly sized banner piles.
///
/// Fills the renderer's finite width proposal before shrinking text to fit at
/// most two lines. All messages reserve the same two-line height at the supplied
/// base font size, even when fitting requires a smaller font. Colors, background
/// and base typography remain caller-owned; the SDK owns text fitting, padding
/// and row allocation. Use `maximumWidth: .greatestFiniteMagnitude` on the banner
/// properties to offer the entire quadrant before reducing the text size.
///
/// The renderer's artwork scale applies once to the whole result. This view
/// does not query screen geometry or change other custom or Liquid Glass content.
public struct BannerPileText: View {
    private let text: String
    private let fontSize: CGFloat
    private let contentPadding: CGFloat

    public init(_ text: String, fontSize: CGFloat = 17, contentPadding: CGFloat = 20) {
        // Error descriptions often include explicit title/detail line breaks.
        // Treat them as wrapping opportunities so later details stay in the
        // same fitted two-line message instead of being hidden by the limit.
        self.text = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        self.fontSize = fontSize.isFinite && fontSize > 0 ? fontSize : 17
        self.contentPadding = contentPadding.isFinite ? max(0, contentPadding) : 20
    }

    public var body: some View {
        Text(text)
            .font(.system(size: fontSize))
            .lineLimit(2)
            .minimumScaleFactor(0.01)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .frame(height: lineHeight * 2)
            .padding(contentPadding)
    }

    private var lineHeight: CGFloat {
        #if os(macOS)
        NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: fontSize))
        #else
        UIFont.systemFont(ofSize: fontSize).lineHeight
        #endif
    }
}
