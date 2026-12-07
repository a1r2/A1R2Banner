import SwiftUI
import A1R2Banner

/// The player owns meaning and presentation; the SDK owns placement, timing,
/// deduplication, stacking and fitting. All content here is fictional.
enum DemoBanner: Hashable, BannerPresentable {
    case channel(String)
    case metadata([String])
    case slow
    case interrupted
    case unreadableError

    private static let fallback = "Couldn’t play this channel."

    private var message: String {
        switch self {
        case .channel(let title): title
        case .metadata(let values): values.joined(separator: " · ")
        case .slow: "The stream is taking longer than expected."
        case .interrupted: "Playback interrupted. The stream stopped responding."
        // This fixture can't fit legibly at half the base font size.
        case .unreadableError: String(repeating: "Synthetic diagnostic payload. ", count: 220)
        }
    }

    var bannerProperties: BannerProperties {
        let isChannel: Bool
        let fill: Color
        switch self {
        case .channel:
            isChannel = true
            fill = Color(red: 0.08, green: 0.23, blue: 0.27)
        case .metadata:
            isChannel = false
            fill = Color(red: 0.10, green: 0.25, blue: 0.42)
        case .slow:
            isChannel = false
            fill = Color(red: 0.43, green: 0.24, blue: 0.07)
        case .interrupted, .unreadableError:
            isChannel = false
            fill = Color(red: 0.48, green: 0.12, blue: 0.19)
        }

        return BannerProperties(
            frame: .zero,
            duration: isChannel ? 6 : 12,
            position: isChannel ? .topTrailing : .bottomTrailing,
            cornerRadius: 13,
            fillColor: fill,
            showAnimation: .easeInOut(duration: 0.28),
            showFrom: isChannel ? .trailing : .bottom,
            renderScale: 1,
            stacks: !isChannel,
            accessibilityLabel: accessibilityMessage,
            maximumWidth: isChannel ? 280 : .greatestFiniteMagnitude
        )
    }

    private var accessibilityMessage: String {
        // Don't announce the diagnostic payload used to exercise fallback.
        if case .unreadableError = self { return Self.fallback }
        return message
    }

    private var rowFontSize: CGFloat {
        #if os(tvOS)
        24
        #else
        16
        #endif
    }

    @ViewBuilder
    func makeContent() -> some View {
        let props = bannerProperties
        Group {
            switch self {
            case .channel:
                Label(message, systemImage: "dot.radiowaves.left.and.right")
                    .font(.system(size: rowFontSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
            case .interrupted, .unreadableError:
                BannerPileText(message, fontSize: rowFontSize, contentPadding: 8,
                               fallbackText: Self.fallback)
            case .metadata:
                BannerPileText(message, fontSize: rowFontSize, contentPadding: 8,
                               fallbackText: "Stream information available.")
            case .slow:
                BannerPileText(message, fontSize: rowFontSize, contentPadding: 8,
                               fallbackText: "The stream is slow.")
            }
        }
        .foregroundStyle(.white)
        .background(props.fillColor, in: RoundedRectangle(cornerRadius: props.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: props.cornerRadius)
                .strokeBorder(.white.opacity(0.2), lineWidth: 1)
        }
    }
}
