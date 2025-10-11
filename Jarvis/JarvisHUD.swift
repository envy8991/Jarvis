import SwiftUI

struct JarvisHUD: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        GeometryReader { geo in
            render(for: geo.size)
        }
    }

    @ViewBuilder
    private func render(for size: CGSize) -> some View {
        let isCompact = size.width < 700
        let controlSize = orbDimension(for: size.width, isCompact: isCompact)

        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.11, blue: 0.18),
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: isCompact ? 24 : 32) {
                    Group {
                        if isCompact {
                            VStack(spacing: 20) {
                                HUDPanel(title: "SYSTEM DIAGNOSTICS", subtitle: vm.missionPhase.displayTitle, icon: "dial.max.fill") {
                                    DiagnosticsGrid(snapshot: vm.telemetry)
                                }

                                VStack(spacing: 16) {
                                    primaryControlButton(size: controlSize)

                                    AudioWaveform(
                                        amplitude: vm.currentAmplitude,
                                        state: vm.waveformState
                                    )
                                    .frame(height: 80)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 20)
                                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                                    StatusStack()
                                        .environmentObject(vm)
                                        .frame(maxWidth: .infinity)
                                }
                                .frame(maxWidth: .infinity)

                                HUDPanel(title: "ENVIRONMENT SCAN", subtitle: vm.telemetry.environment.displayTitle, icon: "sensor.tag.radiowaves.forward") {
                                    EnvironmentReadout(environment: vm.telemetry.environment)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            HStack(alignment: .top, spacing: 24) {
                                HUDPanel(title: "SYSTEM DIAGNOSTICS", subtitle: vm.missionPhase.displayTitle, icon: "dial.max.fill") {
                                    DiagnosticsGrid(snapshot: vm.telemetry)
                                }
                                .frame(maxWidth: size.width > 820 ? 260 : .infinity)

                                VStack(spacing: 20) {
                                    primaryControlButton(size: controlSize)

                                    AudioWaveform(
                                        amplitude: vm.currentAmplitude,
                                        state: vm.waveformState
                                    )
                                    .frame(height: 80)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 24)
                                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                                    StatusStack()
                                        .environmentObject(vm)
                                        .frame(maxWidth: .infinity)
                                }

                                HUDPanel(title: "ENVIRONMENT SCAN", subtitle: vm.telemetry.environment.displayTitle, icon: "sensor.tag.radiowaves.forward") {
                                    EnvironmentReadout(environment: vm.telemetry.environment)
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
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(size.width > 600 ? 32 : 20)
                .frame(maxWidth: .infinity)
                .frame(minHeight: size.height, alignment: .center)
            }

            SettingsAccessButton()
                .environmentObject(vm)

            if vm.showSettings {
                SettingsView()
                    .environmentObject(vm)
                    .padding()
                    .transition(.scale.combined(with: .opacity))
            }
        }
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

    private func primaryControlButton(size: CGFloat) -> some View {
        Button(action: vm.handlePrimaryAction) {
            ZStack {
                Circle()
                    .fill(pulseColor.opacity(0.18))
                    .overlay(
                        Circle()
                            .stroke(pulseColor.opacity(0.4), lineWidth: 2)
                    )

                VStack(spacing: 6) {
                    Text("PRIMARY")
                        .font(.caption.smallCaps())
                        .foregroundStyle(.secondary)

                    Text(vm.missionPhase.displayTitle)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(pulseColor)
                }
                .padding()
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(vm.accessibilityStatusLabel)
        .accessibilityHint("Double-tap to interact with Jarvis")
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

            if let intel = vm.proactiveIntel {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: intel.category.systemImage)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(intel.category.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(intel.title.uppercased())
                            .font(.caption.smallCaps())
                            .foregroundStyle(intel.category.accent)
                        Text(intel.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(intel.category.accent.opacity(0.35), lineWidth: 1)
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            VStack(spacing: 10) {
                ReadinessSummaryRow(status: vm.recognizerReadiness)
                ReadinessSummaryRow(status: vm.speechAuthorizationReadiness)
                ReadinessSummaryRow(status: vm.microphonePermissionReadiness)
            }
            .transition(.opacity)
        }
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

private struct ReadinessSummaryRow: View {
    let status: JarvisViewModel.ReadinessStatus

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle()
                .fill(status.accentColor)
                .frame(width: 10, height: 10)
                .shadow(color: status.accentColor.opacity(0.6), radius: 4)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(status.label.uppercased())
                        .font(.caption.smallCaps())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(status.statusLabel.uppercased())
                        .font(.caption2.smallCaps())
                        .foregroundStyle(status.accentColor)
                }

                if !status.detail.isEmpty {
                    Text(status.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(status.accentColor.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(status.label) status \(status.statusLabel)")
        .accessibilityValue(status.detail)
    }
}

private struct DiagnosticsGrid: View {
    let snapshot: JarvisViewModel.TelemetrySnapshot

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
            DiagnosticCell(label: "CPU", value: snapshot.cpuUsage, unit: "%")
            DiagnosticCell(label: "NETWORK", value: snapshot.networkLoad, unit: "%")
            DiagnosticCell(label: "SYSTEM", value: snapshot.systemIntegrity, unit: "%", accent: .green)
            DiagnosticCell(label: "LATENCY", value: snapshot.latency * 1000, unit: "ms", accent: .yellow)
        }
    }
}

private struct DiagnosticCell: View {
    let label: String
    let value: Double
    let unit: String
    var accent: Color = .cyan

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption2.smallCaps())
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value, format: .number.precision(.fractionLength(1)))
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(accent)
                Text(unit)
                    .font(.footnote)
                    .foregroundStyle(accent.opacity(0.7))
            }
            ProgressView(value: min(max(value / (unit == "ms" ? 200 : 100), 0), 1))
                .tint(accent)
        }
        .padding(12)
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

private struct EnvironmentReadout: View {
    let environment: JarvisViewModel.EnvironmentSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GaugeRow(label: "ATMOS", value: environment.atmosphericPressure, unit: "kPa")
            GaugeRow(label: "TEMP", value: environment.temperature, unit: "°C", accent: .orange)
            GaugeRow(label: "HUMIDITY", value: environment.humidity, unit: "%", accent: .blue)
            GaugeRow(label: "THREAT", value: environment.threatLevel, unit: "/10", accent: .red)
        }
    }
}

private struct GaugeRow: View {
    let label: String
    let value: Double
    let unit: String
    var accent: Color = .cyan

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.caption2.smallCaps())
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value, format: .number.precision(.fractionLength(1)))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(accent)
                Text(unit)
                    .font(.footnote)
                    .foregroundStyle(accent.opacity(0.7))
            }
            GeometryReader { proxy in
                Capsule()
                    .fill(Color.black.opacity(0.5))
                    .frame(height: 8)
                    .overlay(
                        Capsule()
                            .fill(LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.4)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: proxy.size.width * CGFloat(min(max(value / normalizedDenominator, 0), 1)), height: 8), alignment: .leading
                    )
            }
            .frame(height: 8)
        }
    }

    private var normalizedDenominator: Double {
        switch unit {
        case "%": return 100
        case "°C": return 80
        case "kPa": return 120
        case "/10": return 10
        default: return 100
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
