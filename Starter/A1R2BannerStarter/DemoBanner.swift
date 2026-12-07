import SwiftUI
import A1R2Banner

/// Presentation policies from the iptvFaves example, with fictional inputs.
enum DemoBanner: Hashable, BannerPresentable {
    case channel(String)
    case details(title: String, group: String, source: String)
    case favoritesHint
    case playbackError(String)
    case glass

    private static let fallback = "An error occurred. Please try again."
    private static let favoritesMessage = "Press and hold a favorite to edit it."
    private static let bannerFont: CGFloat = 26
    private static let glassNotice = GlassBanner(title: "Added to your favorites",
        subtitle: "North Coast Live", systemImage: "star.fill", tint: .mint, duration: 4)

    var bannerProperties: BannerProperties {
        switch self {
        case .glass: return Self.glassNotice.bannerProperties

        case .channel(let title):
            var props = BannerProperties(
                frame: CGSize(width: 380, height: 160), duration: 4, position: .topTrailing,
                cornerRadius: 25, fillColor: .blue, opacity: 0.9,
                showAnimation: .easeInOut(duration: 0.3), showFrom: .trailing,
                accessibilityLabel: title
            )
            props.relativeSize = CGSize(width: 0.35, height: 0.15)
            return props

        case .details(let title, let group, let source):
            var props = BannerProperties(
                frame: CGSize(width: 440, height: 160), duration: 8, position: .topLeading,
                cornerRadius: 25, fillColor: .gray, opacity: 0.9,
                showAnimation: .easeInOut(duration: 0.5), showFrom: .leading,
                accessibilityLabel: "\(title), \(group), \(source)"
            )
            props.relativeSize = CGSize(width: 0.45, height: 0.17)
            return props

        case .favoritesHint:
            return BannerProperties(
                frame: .zero, duration: 4, position: .bottomLeading,
                cornerRadius: 25, fillColor: .yellow, opacity: 0.9,
                showAnimation: .easeInOut(duration: 0.3), showFrom: .leading,
                textColor: .black, fontSize: Self.bannerFont,
                accessibilityLabel: Self.favoritesMessage
            )

        case .playbackError:
            return BannerProperties(
                frame: .zero, duration: 7.6, position: .bottomTrailing,
                cornerRadius: 25, fillColor: .red, opacity: 0.9,
                showAnimation: .spring(response: 0.5, dampingFraction: 0.6),
                showFrom: .trailing, stacks: true,
                // Leave the artwork scale and quadrant sizing to the SDK.
                maximumWidth: .greatestFiniteMagnitude
            )
        }
    }

    @ViewBuilder
    func makeContent() -> some View {
        let props = bannerProperties
        Group {
            switch self {
            case .glass:
                Self.glassNotice.makeContent()

            case .channel(let title):
                Text(title)
                    .font(.system(size: 34))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .details(let title, let group, let source):
                VStack(alignment: .leading) {
                    Text("Group: \(group)")
                    Text("Title: \(title)")
                    Text("Source: \(source)")
                }
                .font(.system(size: Self.bannerFont))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            case .favoritesHint:
                Text(Self.favoritesMessage)
                    .multilineTextAlignment(.center)
                    .font(.system(size: Self.bannerFont))
                    .lineLimit(3)
                    .padding(20)

            case .playbackError(let message):
                BannerPileText(message, fontSize: Self.bannerFont, fallbackText: Self.fallback)
            }
        }
        .foregroundStyle(props.textColor)
        .background(self == .glass ? .clear : props.fillColor.opacity(props.opacity),
                    in: RoundedRectangle(cornerRadius: props.cornerRadius))
    }
}
