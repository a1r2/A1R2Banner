import SwiftUI
import A1R2Banner

struct ContentView: View {
    @StateObject private var banners = BannerManager<DemoBanner>(stackGap: 11)
    @State private var channel = Channel.coast
    @State private var signal = Signal.playing
    @State private var run: Run?

    private static let ink = Color(red: 0.035, green: 0.063, blue: 0.095)
    private static let mint = Color(red: 0.45, green: 0.94, blue: 0.80)

    /// Optional launch argument for repeatable simulator captures. It goes
    /// through the same scene runner as tapping the corresponding control.
    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--playback-scene"),
           CommandLine.arguments.indices.contains(index + 1),
           let action = Action(rawValue: CommandLine.arguments[index + 1]) {
            _run = State(initialValue: Run(action: action))
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 760
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 28 : 17) {
                    masthead(wide: wide)
                    if wide {
                        HStack(alignment: .top, spacing: 28) {
                            monitor(height: min(495, max(330, geometry.size.height - 230)))
                                .frame(maxWidth: .infinity)
                            controls.frame(width: min(440, geometry.size.width * 0.35))
                        }
                    } else {
                        monitor(height: min(275, max(207, geometry.size.height * 0.34)))
                        controls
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
        .task(id: run) {
            guard let run else { return }
            await play(run)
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
            .frame(height: height)
            // The overlay is on the player surface, never on the transport
            // controls below it. One manager handles every playback banner.
            .bannerOverlay(banners)
            .clipped()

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
        .background(Color(red: 0.065, green: 0.105, blue: 0.15))
        .clipShape(.rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.13)) }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Try a scene")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    run = nil
                    banners.clear()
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
            ForEach(Action.allCases, id: \.self) { action in
                Button {
                    run = Run(action: action)
                } label: {
                    SceneLabel(action: action)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(action.identifier)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @MainActor
    private func play(_ run: Run) async {
        guard self.run == run else { return }
        switch run.action {
        case .switchChannel:
            banners.clear()
            channel = channel == .coast ? .ridge : .coast
            signal = .playing
            banners.enqueue(.channel(channel.title))
            banners.enqueue(.metadata(channel.metadata))
        case .loss:
            banners.clear()
            signal = .buffering
            banners.enqueue(.metadata(channel.metadata))
            do {
                try await Task.sleep(for: .milliseconds(650))
                guard self.run == run else { return }
                banners.enqueue(.slow)
                try await Task.sleep(for: .milliseconds(750))
                guard self.run == run else { return }
                signal = .interrupted
                banners.enqueue(.interrupted)
            } catch {
                // A new scene or Reset superseded this run.
                return
            }
        case .unreadable:
            banners.clear()
            signal = .interrupted
            banners.enqueue(.unreadableError)
        }
    }

    private struct Run: Equatable {
        let id = UUID()
        let action: Action
    }

    private enum Action: String, CaseIterable {
        case switchChannel = "switch-channel"
        case loss = "signal-loss"
        case unreadable

        var identifier: String { "scene-" + rawValue }

        var title: String {
            switch self {
            case .switchChannel: "Switch channel"
            case .loss: "Simulate signal loss"
            case .unreadable: "Try an unreadable error"
            }
        }

        var detail: String {
            switch self {
            case .switchChannel: "Channel ID up top, stream info below."
            case .loss: "Metadata, warning and error share one stack."
            case .unreadable: "A noisy diagnostic becomes a clear message."
            }
        }

        var symbol: String {
            switch self {
            case .switchChannel: "rectangle.2.swap"
            case .loss: "wifi.exclamationmark"
            case .unreadable: "text.badge.xmark"
            }
        }

        var tint: Color {
            switch self {
            case .switchChannel: ContentView.mint
            case .loss: Color(red: 1, green: 0.72, blue: 0.36)
            case .unreadable: Color(red: 1, green: 0.53, blue: 0.57)
            }
        }
    }

    private struct SceneLabel: View {
        let action: Action
        @Environment(\.isFocused) private var focused

        var body: some View {
            HStack(spacing: 11) {
                Image(systemName: action.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(focused ? .black.opacity(0.78) : action.tint)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(action.title).font(.subheadline.weight(.semibold))
                    Text(action.detail)
                        .font(.caption)
                        .foregroundStyle(focused ? .black.opacity(0.72) : .white.opacity(0.68))
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(focused ? .black.opacity(0.72) : .white.opacity(0.68))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 52)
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
        case playing, buffering, interrupted

        var label: String {
            switch self {
            case .playing: "PLAYING"
            case .buffering: "BUFFERING"
            case .interrupted: "INTERRUPTED"
            }
        }

        var tint: Color {
            switch self {
            case .playing: ContentView.mint
            case .buffering: .orange
            case .interrupted: Color(red: 1, green: 0.53, blue: 0.57)
            }
        }
    }

    private enum Channel {
        case coast, ridge

        var title: String { self == .coast ? "North Coast Live" : "Alpine Signal" }
        var program: String { self == .coast ? "Twilight coast" : "Above the tree line" }
        var number: String { self == .coast ? "CH 014" : "CH 027" }
        var metadata: [String] {
            self == .coast ? ["1080p", "H.264", "Stereo"] : ["2160p", "HEVC", "5.1 surround"]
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
