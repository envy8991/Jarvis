import SwiftUI
import AVFoundation
import Speech

struct JarvisHUD: View {
    @EnvironmentObject private var vm: JarvisViewModel
    @State private var starfield = Star.generateField(count: 120)
    @State private var glyphs = DataGlyph.generateGlyphs()
    @State private var auraPhase: Double = 0
    @State private var orbitPhase: Double = 0

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let timestamp = timeline.date.timeIntervalSinceReferenceDate
                render(for: geo.size, time: timestamp)
            }
        }
    }

    @ViewBuilder
    private func render(for size: CGSize, time: TimeInterval) -> some View {
        let isCompact = size.width < 700
        let orbSize = orbDimension(for: size.width, isCompact: isCompact)
        let systemSubtitle = vm.systemStatusDescriptor.uppercased()
        let conversationSubtitle = conversationStatusSubtitle.uppercased()

        ZStack {
            HolographicBackground(stars: starfield, time: time)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                Group {
                    if isCompact {
                        VStack(spacing: 20) {
                            HUDPanel(title: "SYSTEM STATUS", subtitle: systemSubtitle, icon: "dial.max.fill") {
                                SystemStatusGrid()
                                    .environmentObject(vm)
                            }

                            VStack(spacing: 20) {
                                CoreOrb(
                                    time: time,
                                    auraPhase: auraPhase,
                                    orbitPhase: orbitPhase,
                                    glyphs: glyphs,
                                    action: vm.handlePrimaryAction,
                                    pulseColor: pulseColor,
                                    systemImage: vm.primarySystemImage,
                                    size: orbSize
                                )
                                .accessibilityLabel(vm.accessibilityStatusLabel)
                                .accessibilityHint("Double-tap to interact with Jarvis")

                                StatusStack()
                                    .environmentObject(vm)
                                    .frame(maxWidth: .infinity)
                            }

                            HUDPanel(title: "CONVERSATION METRICS", subtitle: conversationSubtitle, icon: "text.bubble.fill") {
                                ConversationMetricsPanel()
                                    .environmentObject(vm)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        HStack(alignment: .top, spacing: 24) {
                            HUDPanel(title: "SYSTEM STATUS", subtitle: systemSubtitle, icon: "dial.max.fill") {
                                SystemStatusGrid()
                                    .environmentObject(vm)
                            }
                            .frame(maxWidth: size.width > 820 ? 260 : .infinity)

                            VStack(spacing: 24) {
                                CoreOrb(
                                    time: time,
                                    auraPhase: auraPhase,
                                    orbitPhase: orbitPhase,
                                    glyphs: glyphs,
                                    action: vm.handlePrimaryAction,
                                    pulseColor: pulseColor,
                                    systemImage: vm.primarySystemImage,
                                    size: orbSize
                                )
                                .accessibilityLabel(vm.accessibilityStatusLabel)
                                .accessibilityHint("Double-tap to interact with Jarvis")

                                StatusStack()
                                    .environmentObject(vm)
                                    .frame(maxWidth: .infinity)
                            }

                            HUDPanel(title: "CONVERSATION METRICS", subtitle: conversationSubtitle, icon: "text.bubble.fill") {
                                ConversationMetricsPanel()
                                    .environmentObject(vm)
                            }
                            .frame(maxWidth: size.width > 820 ? 260 : .infinity)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                HUDPanel(title: "MISSION FEED", subtitle: "LIVE THREAD", icon: "timeline.selection") {
                    ConversationTimeline()
                        .environmentObject(vm)
                }
            }
            .padding(size.width > 600 ? 32 : 20)

            SettingsAccessButton()
                .environmentObject(vm)

            if vm.showSettings {
                SettingsView()
                    .environmentObject(vm)
                    .padding()
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .task {
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) {
                auraPhase = .pi * 2
            }
            withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) {
                orbitPhase = .pi * 2
            }
        }
    }

    private var conversationStatusSubtitle: String {
        if vm.isProcessing { return "Processing" }
        if vm.conversationEntries.isEmpty { return "Awaiting input" }
        return "\(vm.conversationEntries.count) of \(vm.contextLimit) context"
    }

    private var pulseColor: Color {
        if vm.isSpeaking { return Color(red: 0.99, green: 0.26, blue: 0.3) }
        if vm.isListening { return Color(red: 0.34, green: 0.98, blue: 0.78) }
        if vm.isProcessing { return Color(red: 0.98, green: 0.72, blue: 0.12) }
        return Color(red: 0.28, green: 0.93, blue: 0.99)
    }

    private func orbDimension(for width: CGFloat, isCompact: Bool) -> CGFloat {
        let scale: CGFloat = isCompact ? 0.6 : 0.5
        let upperBound: CGFloat = isCompact ? 260 : 360
        let lowerBound: CGFloat = isCompact ? 180 : 220
        let proposed = min(width * scale, upperBound)
        return max(proposed, lowerBound)
    }
}

// MARK: - Background

private struct HolographicBackground: View {
    let stars: [Star]
    let time: TimeInterval

    var body: some View {
        Canvas { context, size in
            let baseGradient = Gradient(colors: [
                Color.black,
                Color(red: 0.02, green: 0.1, blue: 0.18),
                Color(red: 0.01, green: 0.04, blue: 0.12)
            ])
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    baseGradient,
                    center: CGPoint(x: size.width * 0.5, y: size.height * 0.45),
                    startRadius: 0,
                    endRadius: max(size.width, size.height)
                )
            )

            for star in stars {
                let jitter = CGFloat(sin(time * star.speed + star.seed)) * 12 * (1 - star.depth)
                var position = CGPoint(x: star.position.x * size.width, y: star.position.y * size.height)
                position.x += jitter
                position.y += CGFloat(cos(time * star.speed + star.seed)) * 18 * (1 - star.depth)
                position.x.formTruncatingRemainder(dividingBy: size.width)
                position.y.formTruncatingRemainder(dividingBy: size.height)

                let starSize = star.baseSize * CGFloat(1.1 + sin(time * star.speed + star.seed) * 0.2)
                let rect = CGRect(origin: CGPoint(x: position.x, y: position.y), size: CGSize(width: starSize, height: starSize))
                context.fill(Path(ellipseIn: rect), with: .color(Color.cyan.opacity(0.1 + 0.5 * (1 - star.depth))))
            }

            let sweepCount = 6
            for index in 0..<sweepCount {
                let progress = (time / 6 + Double(index) / Double(sweepCount)).truncatingRemainder(dividingBy: 1)
                let angle = Angle(degrees: progress * 360)
                var sweepTransform = CGAffineTransform.identity
                sweepTransform = sweepTransform.translatedBy(x: size.width / 2, y: size.height / 2)
                sweepTransform = sweepTransform.rotated(by: CGFloat(angle.radians))

                var path = Path()
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: size.width * 0.5, y: 0))
                path.addLine(to: CGPoint(x: size.width * 0.5, y: 2))
                path.closeSubpath()

                context.fill(path.applying(sweepTransform), with: .linearGradient(
                    Gradient(colors: [Color.cyan.opacity(0.18), Color.clear]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: 0)
                ))
            }
        }
    }
}

// MARK: - Core Orb

private struct CoreOrb: View {
    let time: TimeInterval
    let auraPhase: Double
    let orbitPhase: Double
    let glyphs: [DataGlyph]
    let action: () -> Void
    let pulseColor: Color
    let systemImage: String
    let size: CGFloat

    var body: some View {
        Button(action: action) {
            let baseSize: CGFloat = 360
            let scale = max(size / baseSize, 0.1)

            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color.black.opacity(0.8), Color.black.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .shadow(color: pulseColor.opacity(0.3), radius: 20, x: 0, y: 10)

                AnimatedAura(time: time, auraPhase: auraPhase, pulseColor: pulseColor)

                ForEach(0..<3, id: \.self) { index in
                    AnimatedRing(index: index, time: time, pulseColor: pulseColor)
                }

                GlyphOrbit(time: time, orbitPhase: orbitPhase, glyphs: glyphs, pulseColor: pulseColor)

                Image(systemName: systemImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 84, height: 84)
                    .foregroundStyle(pulseColor)
                    .shadow(color: pulseColor.opacity(0.9), radius: 16)
            }
            .frame(width: baseSize, height: baseSize)
            .scaleEffect(scale)
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
    }
}

private struct AnimatedRing: View {
    let index: Int
    let time: TimeInterval
    let pulseColor: Color

    private var rotation: Angle {
        Angle(degrees: Double(index + 1) * sin(time * 0.35 + Double(index)) * 18)
    }

    var body: some View {
        Circle()
            .strokeBorder(
                AngularGradient(
                    gradient: Gradient(colors: [pulseColor.opacity(0.7), .clear, pulseColor.opacity(0.4)]),
                    center: .center
                ),
                lineWidth: CGFloat(10 - index * 2)
            )
            .scaleEffect(1 + CGFloat(index) * 0.16)
            .rotationEffect(rotation)
            .blur(radius: CGFloat(index) * 1.5)
            .overlay(
                Circle()
                    .trim(from: 0.05, to: 0.35)
                    .stroke(pulseColor.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .scaleEffect(1 + CGFloat(index) * 0.2)
                    .rotationEffect(Angle(degrees: time * Double(index + 1) * 18).normalized)
            )
    }
}

private struct AnimatedAura: View {
    let time: TimeInterval
    let auraPhase: Double
    let pulseColor: Color

    var body: some View {
        Circle()
            .fill(pulseColor.opacity(0.15 + 0.1 * sin(time * 1.4)))
            .scaleEffect(1.25 + 0.08 * CGFloat(sin(time * 1.6 + auraPhase)))
            .blur(radius: 30)
            .overlay(
                Circle()
                    .stroke(pulseColor.opacity(0.2), lineWidth: 8)
                    .blur(radius: 12)
            )
    }
}

private struct GlyphOrbit: View {
    let time: TimeInterval
    let orbitPhase: Double
    let glyphs: [DataGlyph]
    let pulseColor: Color

    var body: some View {
        ZStack {
            ForEach(glyphs) { glyph in
                let angle = Angle(degrees: (Double(glyph.index) / Double(glyphs.count)) * 360 + (time * glyph.speed * 45) + orbitPhase * 30)
                VStack(spacing: 4) {
                    Text(glyph.label)
                        .font(.caption2.smallCaps())
                        .foregroundStyle(pulseColor.opacity(0.9))
                    Capsule()
                        .fill(pulseColor.opacity(0.45))
                        .frame(width: 2, height: 28)
                }
                .padding(6)
                .background(Color.black.opacity(0.45), in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(pulseColor.opacity(0.4), lineWidth: 1)
                )
                .offset(x: 0, y: -150)
                .rotationEffect(angle)
            }
        }
        .overlay(
            Circle()
                .stroke(pulseColor.opacity(0.2), style: StrokeStyle(lineWidth: 1.2, dash: [4, 8]))
                .scaleEffect(1.2)
        )
    }
}

// MARK: - Status & Panels

private struct StatusStack: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        VStack(spacing: 12) {
            Text("J.A.R.V.I.S.")
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.cyan)
                .shadow(color: Color.cyan.opacity(0.5), radius: 10)

            if let headline = vm.statusHeadline {
                Text(headline.uppercased())
                    .font(.headline.monospaced())
                    .foregroundStyle(.cyan.opacity(0.9))
                    .transition(.opacity)
            }

            Text(vm.systemStatusDescriptor.uppercased())
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)

            if let directive = vm.lastUserPrompt, !directive.isEmpty {
                StatusInfoRow(icon: "person.fill", title: "Last Directive", detail: directive)
            }

            if let response = vm.lastAssistantResponse, !response.isEmpty {
                StatusInfoRow(icon: "sparkles", title: "Latest Response", detail: response)
            }
        }
    }
}

private struct StatusInfoRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.cyan)
                .padding(6)
                .background(Color.black.opacity(0.3), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased())
                    .font(.caption2.smallCaps())
                    .foregroundStyle(.secondary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct HUDPanel<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    @ViewBuilder let content: Content

    init(title: String, subtitle: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(.cyan)
                    .imageScale(.large)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.smallCaps())
                        .foregroundStyle(.secondary)
                    Text(subtitle)
                        .font(.headline.monospaced())
                        .foregroundStyle(.cyan)
                }
                Spacer()
            }

            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.cyan.opacity(0.32), lineWidth: 1)
        )
    }
}

private struct SystemStatusGrid: View {
    @EnvironmentObject private var vm: JarvisViewModel

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            StatusMetricCell(
                label: "Speech Access",
                value: vm.speechAuthorizationStatus.jarvisDisplay,
                icon: "waveform",
                accent: vm.speechAuthorizationStatus.jarvisColor
            )
            StatusMetricCell(
                label: "Mic Access",
                value: vm.microphonePermissionStatus.jarvisDisplay,
                icon: "mic.fill",
                accent: vm.microphonePermissionStatus.jarvisColor
            )
            StatusMetricCell(
                label: "API Key",
                value: vm.apiKeyConfigured ? "Configured" : "Missing",
                icon: "key.fill",
                accent: vm.apiKeyConfigured ? Color.green : Color.orange
            )
            StatusMetricCell(
                label: "Speech Engine",
                value: vm.speechRecognizerAvailable ? "Available" : "Unavailable",
                icon: "cpu",
                accent: vm.speechRecognizerAvailable ? Color.cyan : Color.red
            )
        }
    }
}

private struct StatusMetricCell: View {
    let label: String
    let value: String
    let icon: String
    var accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                Text(label.uppercased())
                    .font(.caption2.smallCaps())
                    .foregroundStyle(.secondary)
            }

            Text(value)
                .font(.callout.weight(.semibold))
                .foregroundStyle(accent)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#Preview("iPhone Portrait") {
    JarvisHUD()
        .environmentObject(JarvisViewModel.previewHUDModel())
        .previewDevice("iPhone 15 Pro")
}

#Preview("Wide Layout") {
    JarvisHUD()
        .environmentObject(JarvisViewModel.previewHUDModel())
        .previewDevice("iPad Pro (12.9-inch) (6th generation)")
        .previewInterfaceOrientation(.landscapeLeft)
}

private extension JarvisViewModel {
    @MainActor
    static func previewHUDModel() -> JarvisViewModel {
        JarvisViewModel()
    }
}

private struct ConversationMetricsPanel: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InsightRow(
                icon: "person.badge.clock.fill",
                title: "Last Directive",
                detail: {
                    if let directive = vm.lastUserPrompt, !directive.isEmpty {
                        return directive
                    }
                    return "None recorded"
                }()
            )
            InsightRow(
                icon: "sparkles",
                title: "Latest Response",
                detail: {
                    if let response = vm.lastAssistantResponse, !response.isEmpty {
                        return response
                    }
                    return "Awaiting output"
                }()
            )
            InsightRow(
                icon: "bolt.horizontal.circle.fill",
                title: "Task Queue",
                detail: vm.isProcessing ? "1 task in flight" : "Idle"
            )
            InsightRow(
                icon: "memorychip",
                title: "Context Usage",
                detail: "\(vm.conversationEntries.count) of \(vm.contextLimit) entries retained"
            )
            InsightRow(
                icon: "waveform.path.ecg",
                title: "Last Latency",
                detail: vm.lastResponseLatency.map { "\($0, format: .number.precision(.fractionLength(2))) seconds" } ?? "Awaiting first response"
            )
        }
    }
}

private struct InsightRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.cyan)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased())
                    .font(.caption2.smallCaps())
                    .foregroundStyle(.secondary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private extension SFSpeechRecognizerAuthorizationStatus {
    var jarvisDisplay: String {
        switch self {
        case .authorized: return "Authorized"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Pending"
        @unknown default: return "Unknown"
        }
    }

    var jarvisColor: Color {
        switch self {
        case .authorized: return .green
        case .denied: return .red
        case .restricted: return .orange
        case .notDetermined: return .yellow
        @unknown default: return .gray
        }
    }
}

private extension AVAudioSession.RecordPermission {
    var jarvisDisplay: String {
        switch self {
        case .granted: return "Granted"
        case .denied: return "Denied"
        case .undetermined: return "Pending"
        @unknown default: return "Unknown"
        }
    }

    var jarvisColor: Color {
        switch self {
        case .granted: return .green
        case .denied: return .red
        case .undetermined: return .yellow
        @unknown default: return .gray
        }
    }
}

private struct ConversationTimeline: View {
    @EnvironmentObject private var vm: JarvisViewModel
    @State private var manualPrompt: String = ""
    @FocusState private var isPromptFocused: Bool

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                QuickActions()
                Spacer()
                if let latency = vm.lastResponseLatency {
                    Text("Latency \(latency, format: .number.precision(.fractionLength(2)))s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 18) {
                        if vm.conversationEntries.isEmpty {
                            Text("Awaiting directive feed.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 32)
                        } else {
                            ForEach(Array(vm.conversationEntries.enumerated()), id: \.1.id) { _, entry in
                                TimelineRow(entry: entry)
                                    .id(entry.id)
                            }
                        }
                    }
                }
                .onChange(of: vm.conversationEntries.last?.id) { id in
                    guard let id else { return }
                    withAnimation(.easeInOut(duration: 0.4)) {
                        proxy.scrollTo(id, anchor: .bottom)
                    }
                }
            }

            HStack(spacing: 12) {
                TextField("Issue command", text: $manualPrompt, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .disabled(vm.isProcessing)
                    .focused($isPromptFocused)
                    .submitLabel(.send)
                    .onSubmit(sendManualPrompt)

                Button(action: sendManualPrompt) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .padding(10)
                        .background(Circle().fill(Color.cyan.opacity(canSendPrompt ? 0.4 : 0.16)))
                }
                .disabled(!canSendPrompt)
            }
        }
        .padding(20)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .stroke(Color.cyan.opacity(0.28), lineWidth: 1)
        )
    }

    private var canSendPrompt: Bool {
        !vm.isProcessing && !manualPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func sendManualPrompt() {
        let trimmed = manualPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        vm.submitManualPrompt(trimmed)
        manualPrompt = ""
        isPromptFocused = false
    }
}

private struct QuickActions: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        HStack(spacing: 12) {
            Button { vm.requestMissionBrief() } label: {
                Label("Brief", systemImage: "text.book.closed.fill")
            }
            Button { vm.requestThreatHighlights() } label: {
                Label("Threats", systemImage: "exclamationmark.triangle.fill")
            }
            Button { vm.requestSummary() } label: {
                Label("Summary", systemImage: "list.bullet.rectangle")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.cyan)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.3), in: Capsule())
}
}

private struct TimelineRow: View {
    let entry: ConversationEntry

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 10) {
                Circle()
                    .fill(roleColor)
                    .frame(width: 10, height: 10)
                    .shadow(color: roleColor.opacity(0.6), radius: 4)
                Rectangle()
                    .fill(Color.cyan.opacity(0.2))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(headerTitle)
                        .font(.caption.smallCaps())
                        .foregroundStyle(roleColor)
                    Spacer()
                    Text(entry.timestamp, style: .time)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(entry.text)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(roleColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(roleColor.opacity(0.25), lineWidth: 1)
                .padding(.leading, 20)
        )
        .padding(.leading, 8)
        .transition(.move(edge: entry.role == .assistant ? .trailing : .leading).combined(with: .opacity))
    }

    private var roleColor: Color {
        switch entry.role {
        case .user: return Color(red: 0.7, green: 0.9, blue: 1)
        case .assistant: return Color(red: 0.28, green: 0.93, blue: 0.99)
        case .system: return Color.yellow
        }
    }

    private var headerTitle: String {
        switch entry.role {
        case .user: return "Commander"
        case .assistant: return "Jarvis"
        case .system: return "System"
        }
    }
}

private struct SettingsAccessButton: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                        vm.showSettings.toggle()
                    }
                } label: {
                    Image(systemName: "gearshape.fill")
                        .foregroundColor(.cyan)
                        .padding(12)
                        .background(Color.black.opacity(0.5), in: Circle())
                        .shadow(color: .cyan.opacity(0.5), radius: 10)
                }
            }
            Spacer()
        }
        .padding()
    }
}

// MARK: - Support Types

private struct Star: Identifiable {
    let id = UUID()
    let position: CGPoint
    let depth: CGFloat
    let speed: Double
    let seed: Double
    let baseSize: CGFloat

    static func generateField(count: Int) -> [Star] {
        (0..<count).map { _ in
            Star(
                position: CGPoint(x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0...1)),
                depth: CGFloat.random(in: 0.2...0.95),
                speed: Double.random(in: 0.4...1.4),
                seed: Double.random(in: 0...(.pi * 2)),
                baseSize: CGFloat.random(in: 0.8...2.8)
            )
        }
    }
}

private struct DataGlyph: Identifiable {
    let id = UUID()
    let index: Int
    let label: String
    let speed: Double

    static func generateGlyphs() -> [DataGlyph] {
        let labels = ["ARC-REACTOR", "PROTOCOL", "SHIELDING", "NETWORK", "VIBRANIUM", "SATLINK", "DIAGNOSTICS", "SUBROUTINE"]
        return labels.enumerated().map { index, label in
            DataGlyph(index: index, label: label, speed: Double.random(in: 0.6...1.2))
        }
    }

    var primarySystemImage: String {
        "waveform"
    }
}

private extension Angle {
    var normalized: Angle {
        Angle(degrees: degrees.truncatingRemainder(dividingBy: 360))
    }
}
