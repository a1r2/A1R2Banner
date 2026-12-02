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
    private let fallbackText: String?

    public init(_ text: String, fontSize: CGFloat = 17, contentPadding: CGFloat = 20) {
        // Error descriptions often include explicit title/detail line breaks.
        // Treat them as wrapping opportunities so later details stay in the
        // same fitted two-line message instead of being hidden by the limit.
        self.text = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        self.fontSize = fontSize.isFinite && fontSize > 0 ? fontSize : 17
        self.contentPadding = contentPadding.isFinite ? max(0, contentPadding) : 20
        self.fallbackText = nil
    }

    /// A caller-localized fallback for blank content or a message that would
    /// need less than half the base font size to fit. Existing initializers keep
    /// their original fitting policy. Error semantics/localization stay with the host.
    public init(_ text: String, fontSize: CGFloat = 17, contentPadding: CGFloat = 20,
                fallbackText: String) {
        self.text = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        self.fontSize = fontSize.isFinite && fontSize > 0 ? fontSize : 17
        self.contentPadding = contentPadding.isFinite ? max(0, contentPadding) : 20
        self.fallbackText = BannerPileTextContent.isBlank(fallbackText) ? nil : fallbackText
    }

    public var body: some View {
        Group {
            if let fallbackText {
                GeometryReader { geometry in
                    fittedText(BannerPileTextContent.displayText(text, fallback: fallbackText,
                        width: geometry.size.width, fontSize: fontSize), minimumScale: 0.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                fittedText(text, minimumScale: 0.01)
                    .frame(maxWidth: .infinity)
            }
        }
            .frame(height: lineHeight * 2)
            .padding(contentPadding)
    }

    private func fittedText(_ message: String, minimumScale: CGFloat) -> some View {
        Text(message)
            .font(.system(size: fontSize))
            .lineLimit(2)
            .minimumScaleFactor(minimumScale)
            .multilineTextAlignment(.center)
    }

    private var lineHeight: CGFloat {
        #if os(macOS)
        NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: fontSize))
        #else
        UIFont.systemFont(ofSize: fontSize).lineHeight
        #endif
    }
}

/// Pure content selection under the renderer's local width proposal. Keeping
/// this in the SDK prevents client-side text measurements and fitting workarounds.
enum BannerPileTextContent {
    static func isBlank(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy {
            CharacterSet.whitespacesAndNewlines.contains($0)
                || CharacterSet.controlCharacters.contains($0)
                || $0.properties.generalCategory == .format
        }
    }

    static func displayText(_ text: String, fallback: String, width: CGFloat, fontSize: CGFloat) -> String {
        guard !isBlank(text), width.isFinite, width > 0 else { return fallback }
        let minimumSize = fontSize * 0.5
        #if os(macOS)
        let font = NSFont.systemFont(ofSize: minimumSize)
        let lineHeight = NSLayoutManager().defaultLineHeight(for: font)
        #else
        let font = UIFont.systemFont(ofSize: minimumSize)
        let lineHeight = font.lineHeight
        #endif
        let required = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil)
        return required.height <= lineHeight * 2 + 0.5 ? text : fallback
    }
}
