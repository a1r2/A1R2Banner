import SwiftUI
import A1R2Banner

struct ContentView: View {
    @StateObject private var banners = BannerManager<DemoBanner>()
    @State private var unavailable: Set<Channel> = []
    @State private var channel = Channel.coast
    @State private var signal = Signal.playing
    @State private var didRunFixture = false
    private let launchScene: Action?
    private let previewPile: Bool
    private let showTapMarkers: Bool
    @State private var markedTap: Action?
    @State private var tapID = UUID()

    private static let ink = Color(red: 0.035, green: 0.063, blue: 0.095)
    private static let mint = Color(red: 0.45, green: 0.94, blue: 0.80)

    /// Optional launch arguments repeat the same events as the scene controls.
    init() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--playback-scene"),
           args.indices.contains(index + 1) {
            launchScene = Action(rawValue: args[index + 1])
        } else {
            launchScene = nil
        }
        previewPile = args.contains("--stack-preview")
        showTapMarkers = args.contains("--touch-markers")
    }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 760
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 28 : 17) {
                    masthead(wide: wide)
                    if wide {
                        HStack(alignment: .top, spacing: 28) {
                            controls(compact: false).frame(width: min(400, geometry.size.width * 0.30))
                            monitor(height: min(495, max(330, geometry.size.height - 230)))
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        monitor(height: min(285, max(235, geometry.size.height * 0.37)))
                        controls(compact: true)
                    }
                }
                .frame(maxWidth: 1350)
                .padding(.horizontal, wide ? 36 : 18)
                .padding(.vertical, wide ? 30 : 14)
                .frame(maxWidth: .infinity)
            }
            .scrollClipDisabled()
        }
        .background(Self.ink.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task {
            guard !didRunFixture, let launchScene else { return }
            didRunFixture = true
            activate(launchScene)
            if previewPile && launchScene == .loss {
                for _ in 0..<2 {
                    do { try await Task.sleep(for: .milliseconds(600)) }
                    catch { return }
                    activate(.loss)
                }
            }
        }
    }

    private func masthead(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("A1R2BANNER", systemImage: "waveform.path")
                .font(.system(.caption, design: .monospaced, weight: .bold))
                .tracking(2)
                .foregroundStyle(Self.mint)
            Text("Playback lab")
                .font(.system(size: wide ? 52 : 37, weight: .bold, design: .rounded))
                .accessibilityAddTraits(.isHeader)
            Text("See how banners behave during a stream.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func monitor(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                SignalLandscape(channel: channel)
                    .accessibilityHidden(true)
                if signal == .interrupted {
                    Color.black.opacity(0.60)
                    browserSurface
                } else if !isShowingDetails {
                    feedBadge
                }
            }
            .frame(height: height)
            // Keep the queue attached through the player/browser transition.
            // The visible screen is also the sizing reference, excluding the
            // simulator's outer window, scene controls and monitor footer.
            .overlay {
                Color.clear
                    .bannerOverlay(banners, referenceShortEdge: 1080)
                    .allowsHitTesting(false)
            }
            .clipped()

            monitorFooter
        }
        .background(Color(red: 0.065, green: 0.105, blue: 0.15))
        .clipShape(.rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.13)) }
    }

    private var browserSurface: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Back to channels").font(.title3.weight(.semibold))
            ForEach(Channel.allCases, id: \.self) { item in
                Label(item.title, systemImage: unavailable.contains(item) ? "exclamationmark.circle" : "play.circle")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(unavailable.contains(item) ? .white.opacity(0.60) : .white)
                    .lineLimit(1)
            }
        }
        .padding(15)
    }

    private var isShowingDetails: Bool {
        banners.items.contains { item in
            if case .details = item.banner { return true }
            return false
        }
    }

    private var feedBadge: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("SIMULATED FEED", systemImage: "dot.radiowaves.left.and.right")
                .font(.system(.caption2, design: .monospaced, weight: .semibold))
                .tracking(1)
            Text(channel.number)
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(15)
    }

    private var monitorFooter: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(channel.title)
                    .font(.headline)
                Text(channel.program)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Label(signal.label, systemImage: "circle.fill")
                .font(.system(.caption, design: .monospaced, weight: .semibold))
                .foregroundStyle(signal.tint)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func controls(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Try a scene")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    banners.clear()
                    unavailable.removeAll()
                    channel = .coast
                    signal = .playing
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .fixedSize()
                }
                .buttonStyle(.bordered)
                .tint(Self.mint)
                .accessibilityIdentifier("scene-reset")
            }
            if compact {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(Action.allCases, id: \.self) { sceneButton($0, compact: true) }
                }
            } else {
                ForEach(Action.allCases, id: \.self) { sceneButton($0, compact: false) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sceneButton(_ action: Action, compact: Bool) -> some View {
        Button {
            if showTapMarkers {
                markedTap = action
                tapID = UUID()
            }
            activate(action)
        } label: {
            SceneLabel(action: action, compact: compact)
                .overlay(alignment: .trailing) {
                    if markedTap == action {
                        TapMarker().id(tapID).padding(.trailing, 12)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(action.title)
        .accessibilityHint(action.detail)
        .accessibilityIdentifier(action.identifier)
    }

    @MainActor
    private func activate(_ action: Action) {
        switch action {
        case .switchChannel:
            banners.clear()
            channel = channel.next
            signal = .playing
            banners.enqueue(.channel(channel.title))

        case .loss:
            channel = channel.next
            unavailable.insert(channel)
            signal = .interrupted
            // One terminal error per attempt. No synthetic metadata or
            // pre-error warning; distinct failures can overlap naturally.
            banners.enqueue(.playbackError(channel.failure))

        case .unreadable:
            banners.clear()
            signal = .interrupted
            banners.enqueue(.playbackError(
                String(repeating: "Synthetic diagnostic payload. ", count: 220)
            ))

        case .details:
            banners.clear()
            signal = .playing
            banners.enqueue(.details(
                title: channel.title, group: channel.group, source: channel.source
            ))

        case .glass:
            banners.clear()
            channel = .coast
            signal = .playing
            banners.enqueue(.glass)

        case .favorites:
            banners.clear()
            signal = .playing
            banners.enqueue(.favoritesHint)
        }
    }

    private enum Action: String, CaseIterable {
        case switchChannel = "switch-channel"
        case loss = "signal-loss"
        case unreadable
        case details
        case favorites
        case glass

        var identifier: String { "scene-" + rawValue }

        var title: String {
            switch self {
            case .switchChannel: "Switch channel"
            case .loss: "Try unavailable channel"
            case .unreadable: "Try an unreadable error"
            case .details: "Show channel details"
            case .favorites: "Show favorites hint"
            case .glass: "Show Liquid Glass"
            }
        }

        var compactTitle: String {
            switch self {
            case .switchChannel: "Switch channel"
            case .loss: "Unavailable channel"
            case .unreadable: "Unreadable error"
            case .details: "Channel details"
            case .favorites: "Favorites hint"
            case .glass: "Liquid Glass"
            }
        }

        var detail: String {
            switch self {
            case .switchChannel: "One channel banner in the top-right corner."
            case .loss: "One error per tap. Repeat to build the pile."
            case .unreadable: "A noisy diagnostic becomes a clear message."
            case .details: "A top-left card with the group, title and source."
            case .favorites: "A non-stacking editing hint in the bottom left."
            case .glass: "A glass confirmation centered above the feed."
            }
        }

        var symbol: String {
            switch self {
            case .switchChannel: "rectangle.2.swap"
            case .loss: "wifi.exclamationmark"
            case .unreadable: "text.badge.xmark"
            case .details: "info.circle"
            case .favorites: "star"
            case .glass: "sparkles"
            }
        }

        var tint: Color {
            switch self {
            case .switchChannel: ContentView.mint
            case .loss: Color(red: 1, green: 0.72, blue: 0.36)
            case .unreadable: Color(red: 1, green: 0.53, blue: 0.57)
            case .details: Color(red: 0.69, green: 0.78, blue: 1)
            case .favorites: Color(red: 1, green: 0.86, blue: 0.44)
            case .glass: ContentView.mint
            }
        }
    }

    // Opt-in recording cue on the button that actually received a tap.
    private struct TapMarker: View {
        @State private var faded = false
        var body: some View {
            Circle()
                .strokeBorder(.white, lineWidth: 2)
                .background(.mint.opacity(0.6), in: .circle)
                .frame(width: 22, height: 22)
                .scaleEffect(faded ? 1.6 : 0.8)
                .opacity(faded ? 0 : 1)
                .onAppear {
                    withAnimation(.easeOut(duration: 0.45)) { faded = true }
                }
        }
    }

    private struct SceneLabel: View {
        let action: Action
        let compact: Bool
        @Environment(\.isFocused) private var focused

        var body: some View {
            HStack(spacing: 11) {
                Image(systemName: action.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(focused ? .black.opacity(0.78) : action.tint)
                    .frame(width: compact ? 24 : 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(compact ? action.compactTitle : action.title)
                        .font(compact ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
                    if !compact {
                        Text(action.detail)
                            .font(.caption)
                            .foregroundStyle(focused ? .black.opacity(0.72) : .white.opacity(0.68))
                    }
                }
                Spacer(minLength: 6)
                if !compact {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(focused ? .black.opacity(0.72) : .white.opacity(0.68))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 7 : 10)
            .frame(minHeight: compact ? 44 : 52)
            .background(.white.opacity(focused ? 0.96 : 0.055), in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(focused ? action.tint : .white.opacity(0.12), lineWidth: focused ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 12))
            .foregroundStyle(focused ? .black : .white)
        }
    }

    private enum Signal {
        case playing, interrupted

        var label: String {
            switch self {
            case .playing: "PLAYING"
            case .interrupted: "INTERRUPTED"
            }
        }

        var tint: Color {
            switch self {
            case .playing: ContentView.mint
            case .interrupted: Color(red: 1, green: 0.53, blue: 0.57)
            }
        }
    }

    private enum Channel: CaseIterable {
        case coast, ridge, harbor

        var next: Self {
            switch self {
            case .coast: .ridge
            case .ridge: .harbor
            case .harbor: .coast
            }
        }

        var title: String {
            switch self {
            case .coast: "North Coast Live"
            case .ridge: "Alpine Signal"
            case .harbor: "Harbor Watch"
            }
        }

        var program: String {
            switch self {
            case .coast: "Twilight coast"
            case .ridge: "Above the tree line"
            case .harbor: "Evening harbor"
            }
        }

        var number: String {
            switch self {
            case .coast: "CH 014"
            case .ridge: "CH 027"
            case .harbor: "CH 042"
            }
        }

        var group: String { "Scenic channels" }
        var source: String { "demo.example/channel/" + number.suffix(3) }

        var failure: String {
            let reason: String
            switch self {
            case .coast: reason = "The server stopped responding. Try again later."
            case .ridge: reason = "The stream took too long to start."
            case .harbor: reason = "This source could not be opened."
            }
            return "Item unavailable: \(title)\n\(reason)"
        }
    }

    /// Small procedural “channel artwork” so the sample has no asset license,
    /// network dependency or bundled stream.
    private struct SignalLandscape: View {
        let channel: Channel

        var body: some View {
            let coast = channel == .coast
            ZStack {
                LinearGradient(colors: [
                    Color(red: 0.04, green: 0.16, blue: 0.27),
                    coast ? Color(red: 0.15, green: 0.42, blue: 0.46) : Color(red: 0.31, green: 0.26, blue: 0.46),
                    Color(red: 0.06, green: 0.15, blue: 0.22)
                ], startPoint: .top, endPoint: .bottom)
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    let sun = CGRect(x: w * 0.62, y: h * 0.19, width: h * 0.28, height: h * 0.28)
                    context.fill(Path(ellipseIn: sun),
                                 with: .color(Color(red: 1, green: 0.75, blue: 0.45)))
                    for layer in 0..<4 {
                        var ridge = Path()
                        ridge.move(to: CGPoint(x: 0, y: h))
                        for step in 0...64 {
                            let x = Double(step) / 64
                            let phase = Double(layer) * 1.18 + (coast ? 0 : 1.65)
                            let contour = sin(x * 8 + phase) * 0.078 + sin(x * 17 - phase) * 0.022
                            let y = 0.48 + Double(layer) * 0.105 + contour
                            ridge.addLine(to: CGPoint(x: x * w, y: y * h))
                        }
                        ridge.addLine(to: CGPoint(x: w, y: h))
                        ridge.closeSubpath()
                        context.fill(ridge, with: .color(Color(
                            red: 0.07 - Double(layer) * 0.012,
                            green: 0.24 - Double(layer) * 0.036,
                            blue: 0.29 - Double(layer) * 0.038
                        )))
                    }
                }
                LinearGradient(colors: [.black.opacity(0.48), .clear, .black.opacity(0.24)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

#Preview { ContentView() }
