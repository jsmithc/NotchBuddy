import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchShape: Shape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let ear = min(topEarRadius, rect.width / 6, rect.height / 2)
        let bottom = min(bottomCornerRadius, (rect.width - 2 * ear) / 2, rect.height - ear)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

struct NotchBuddyView: View {
    let state: BuddyState
    let geometry: NotchGeometry

    private var accent: Color { state.prefs.accent.color }

    private var hasWingActivity: Bool {
        guard state.prefs.showWings else { return false }
        return state.audio.track.isPlaying || state.timer.isRunning || !state.ramShelf.items.isEmpty
    }

    private var collapsedWidth: CGFloat {
        let base = geometry.notchWidth + 24
        return hasWingActivity ? base + 116 : base
    }

    private var currentWidth: CGFloat {
        state.isExpanded ? state.prefs.widthPreset.width : collapsedWidth
    }

    private var currentHeight: CGFloat {
        state.isExpanded ? state.prefs.widthPreset.height : geometry.notchHeight
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear

            notchBody
                .frame(width: currentWidth, height: currentHeight)
                .background(
                    NotchShape(
                        topEarRadius: state.isExpanded ? 15 : 9,
                        bottomCornerRadius: state.isExpanded ? 26 : 11
                    )
                    .fill(Color.black)
                    .shadow(
                        color: .black.opacity(state.isExpanded ? 0.55 : 0.0),
                        radius: state.isExpanded ? 20 : 0,
                        x: 0,
                        y: state.isExpanded ? 10 : 0
                    )
                )
                .overlay(
                    NotchShape(
                        topEarRadius: state.isExpanded ? 15 : 9,
                        bottomCornerRadius: state.isExpanded ? 26 : 11
                    )
                    .stroke(
                        state.isDragTargeted
                            ? accent
                            : Color.white.opacity(state.isExpanded ? 0.13 : 0.0),
                        lineWidth: state.isDragTargeted ? 1.8 : 0.75
                    )
                )
                .clipShape(
                    NotchShape(
                        topEarRadius: state.isExpanded ? 15 : 9,
                        bottomCornerRadius: state.isExpanded ? 26 : 11
                    )
                )
                .contentShape(Rectangle())
                .onDrop(of: [.fileURL], isTargeted: Binding(
                    get: { state.isDragTargeted },
                    set: { targeted in
                        state.isDragTargeted = targeted
                        if targeted {
                            state.expand(tab: .ramShelf)
                        }
                    }
                )) { providers in
                    handleFileDrop(providers: providers)
                }
                .animation(.spring(response: 0.34, dampingFraction: 0.85), value: state.isExpanded)
                .animation(.spring(response: 0.30, dampingFraction: 0.84), value: hasWingActivity)
                .animation(.spring(response: 0.30, dampingFraction: 0.84), value: state.prefs.widthPreset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var notchBody: some View {
        ZStack(alignment: .top) {
            collapsedWings
                .opacity(state.isExpanded ? 0 : 1)
                .scaleEffect(state.isExpanded ? 0.92 : 1.0, anchor: .top)
                .allowsHitTesting(!state.isExpanded)

            expandedWorkspace
                .opacity(state.isExpanded ? 1 : 0)
                .scaleEffect(state.isExpanded ? 1.0 : 0.90, anchor: .top)
                .blur(radius: state.isExpanded ? 0 : 5)
                .allowsHitTesting(state.isExpanded)
        }
    }

    private var collapsedWings: some View {
        HStack(spacing: 0) {
            if hasWingActivity {
                HStack(spacing: 5) {
                    if state.audio.track.isPlaying {
                        BuddyEqualizer(isPlaying: true, color: accent)
                    } else if !state.ramShelf.items.isEmpty {
                        Image(systemName: "memorychip")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent)
                        Text("\(state.ramShelf.items.count)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
                .frame(width: 52, alignment: .center)
                .padding(.leading, 10)

                Spacer(minLength: geometry.notchWidth)

                HStack(spacing: 4) {
                    if state.timer.isRunning {
                        Text(state.timer.formattedRemaining)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.orange)
                    } else if state.audio.track.isPlaying {
                        Image(systemName: "music.note")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                }
                .frame(width: 52, alignment: .center)
                .padding(.trailing, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var expandedWorkspace: some View {
        VStack(spacing: 10) {
            // Header Bar
            HStack(spacing: 6) {
                // Main Tabs
                HStack(spacing: 3) {
                    ForEach(state.prefs.visibleMainTabs) { tab in
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                state.selectedTab = tab
                            }
                            if tab == .aiChat || tab == .clipboard || tab == .tools {
                                state.onRequestKeyFocus?()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(tab.rawValue)
                                    .font(.system(size: 11, weight: .semibold))
                                if tab == .ramShelf && !state.ramShelf.items.isEmpty {
                                    Text("\(state.ramShelf.items.count)")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(accent.opacity(0.85), in: Capsule())
                                        .foregroundStyle(.white)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(
                                state.selectedTab == tab
                                    ? accent.opacity(0.24)
                                    : Color.clear,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .stroke(
                                        state.selectedTab == tab ? accent.opacity(0.55) : Color.clear,
                                        lineWidth: 0.75
                                    )
                            )
                            .foregroundStyle(state.selectedTab == tab ? .white : .white.opacity(0.58))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 4)

                // Update Available Pill
                if let release = state.updater.availableRelease {
                    Button {
                        state.selectedTab = .settings
                    } label: {
                        Label("v\(release.version)", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.24), in: Capsule())
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                    .help("NotchBuddy v\(release.version) is available")
                }

                // Compact Status
                HStack(spacing: 5) {
                    Text(state.clockText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 2) {
                        Image(systemName: state.isPluggedIn ? "bolt.fill" : "battery.75percent")
                            .font(.system(size: 9))
                            .foregroundStyle(state.isPluggedIn ? .green : .white.opacity(0.6))
                        Text("\(state.batteryPercent)%")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }

                // Customize Toggle
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        if state.selectedTab == .settings {
                            state.selectedTab = state.prefs.visibleMainTabs.first ?? .audio
                        } else {
                            state.selectedTab = .settings
                            state.onRequestKeyFocus?()
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(state.selectedTab == .settings ? accent : .white.opacity(0.75))
                        .frame(width: 24, height: 22)
                        .background(
                            state.selectedTab == .settings ? accent.opacity(0.22) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help("Customize NotchBuddy")

                // Pin Toggle
                Button {
                    state.isPinned.toggle()
                } label: {
                    Image(systemName: state.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(state.isPinned ? .orange : .white.opacity(0.75))
                        .frame(width: 24, height: 22)
                        .background(
                            state.isPinned ? Color.orange.opacity(0.20) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help(state.isPinned ? "Unpin Notch" : "Pin Notch Open")
            }
            .padding(.top, max(8, geometry.notchHeight - 20))
            .padding(.horizontal, 22)

            // Active Tab Content
            Group {
                switch state.selectedTab {
                case .audio:
                    AudioTabView(state: state)
                case .clipboard:
                    ClipboardTabView(state: state)
                case .ramShelf:
                    RAMShelfTabView(state: state)
                case .aiChat:
                    AIChatTabView(state: state)
                case .tools:
                    ToolsTabView(state: state)
                case .settings:
                    CustomizeTabView(state: state)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
        }
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var resolved: URL?
                if let data = item as? Data {
                    resolved = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolved = url
                } else if let str = item as? String {
                    resolved = URL(string: str)
                }
                if let url = resolved {
                    Task { @MainActor in
                        state.ramShelf.ingestFiles([url])
                    }
                }
            }
        }
        return accepted
    }
}

struct BuddyEqualizer: View {
    let isPlaying: Bool
    let color: Color
    @State private var phase = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1)
                    .fill(color)
                    .frame(width: 2.5, height: barHeight(for: idx))
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.36 + Double(idx) * 0.12).repeatForever(autoreverses: true)
                            : .default,
                        value: phase
                    )
            }
        }
        .frame(height: 12)
        .onAppear { if isPlaying { phase = true } }
        .onChange(of: isPlaying) { _, playing in phase = playing }
    }

    private func barHeight(for index: Int) -> CGFloat {
        guard isPlaying else { return 3 }
        return phase ? [11, 5, 10][index] : [4, 12, 5][index]
    }
}
