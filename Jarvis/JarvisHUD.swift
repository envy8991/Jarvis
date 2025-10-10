import SwiftUI

struct JarvisHUD: View {
    @EnvironmentObject var vm: JarvisViewModel
    @State private var particles: [Particle] = []
    private let particleCount = 48

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [.black, Color(red: 0.03, green: 0.11, blue: 0.2)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                ForEach(particles) { particle in
                    Circle()
                        .fill(Color.cyan.opacity(particle.opacity))
                        .frame(width: particle.size, height: particle.size)
                        .position(x: particle.x, y: particle.y)
                        .blur(radius: 2)
                }

                VStack(spacing: 28) {
                    Spacer()

                    Button(action: vm.handlePrimaryAction) {
                        ZStack {
                            Circle()
                                .stroke(pulseColor.opacity(0.35), lineWidth: 6)
                                .scaleEffect(1.1)
                                .blur(radius: 1)

                            Circle()
                                .fill(pulseColor.opacity(0.15))
                                .frame(width: 120 + vm.speakAmplitude * 110, height: 120 + vm.speakAmplitude * 110)
                                .animation(.easeInOut(duration: 0.06), value: vm.speakAmplitude)

                            Image(systemName: vm.primarySystemImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 72, height: 72)
                                .foregroundStyle(pulseColor)
                                .shadow(color: pulseColor.opacity(0.6), radius: 8)
                        }
                        .frame(width: min(geo.size.width * 0.6, 340), height: min(geo.size.width * 0.6, 340))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(vm.accessibilityLabel)
                    .accessibilityHint("Double-tap to interact with Jarvis")

                    VStack(spacing: 8) {
                        Text("J.A.R.V.I.S.")
                            .font(.title).fontWeight(.heavy)
                            .foregroundStyle(pulseColor)
                            .shadow(color: pulseColor.opacity(0.4), radius: 4)

                        if let headline = vm.statusHeadline {
                            Text(headline)
                                .font(.headline)
                                .foregroundStyle(.cyan.opacity(0.85))
                                .transition(.opacity)
                        }
                    }

                    VStack(spacing: 14) {
                        AudioWaveform(amplitude: vm.currentAmplitude, state: vm.waveformState)
                            .frame(height: 72)

                        ConversationView()
                            .environmentObject(vm)
                            .frame(maxWidth: 520)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))

                        DiagnosticsPanel()
                            .environmentObject(vm)
                    }
                    .padding(.horizontal)

                    Spacer()
                }

                VStack {
                    HStack {
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                vm.showSettings.toggle()
                            }
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .foregroundColor(.cyan)
                                .padding(10)
                                .background(Color.black.opacity(0.5), in: Circle())
                        }
                        .padding()
                    }
                    Spacer()
                }

                if vm.showSettings {
                    SettingsView()
                        .environmentObject(vm)
                        .padding()
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .onAppear { initializeParticles(in: geo.size) }
            .onChange(of: geo.size) { initializeParticles(in: $0) }
            .onReceive(vm.particleTimer) { _ in
                updateParticles(in: geo.size)
            }
            .alert(isPresented: $vm.showAlert) {
                Alert(title: Text("Warning"), message: Text(vm.alertMessage), dismissButton: .default(Text("OK")))
            }
        }
    }

    private var pulseColor: Color {
        if vm.isSpeaking { return .red }
        if vm.isListening { return .green }
        if vm.isProcessing { return .yellow }
        return .cyan
    }

    private struct Particle: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var size: CGFloat
        var opacity: Double
        var vx: CGFloat
        var vy: CGFloat
    }

    private func initializeParticles(in size: CGSize) {
        particles = (0..<particleCount).map { _ in
            Particle(
                x: .random(in: 0...size.width),
                y: .random(in: 0...size.height),
                size: .random(in: 2...6),
                opacity: .random(in: 0.08...0.35),
                vx: .random(in: -0.4...0.4),
                vy: .random(in: -0.4...0.4)
            )
        }
    }

    private func updateParticles(in size: CGSize) {
        for index in particles.indices {
            particles[index].x += particles[index].vx
            particles[index].y += particles[index].vy

            if particles[index].x < 0 { particles[index].x = size.width }
            if particles[index].x > size.width { particles[index].x = 0 }
            if particles[index].y < 0 { particles[index].y = size.height }
            if particles[index].y > size.height { particles[index].y = 0 }
        }
    }
}

private struct ConversationView: View {
    @EnvironmentObject var vm: JarvisViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if vm.conversation.isEmpty {
                Text("Awaiting your first directive…")
                    .font(.footnote.monospaced())
                    .foregroundStyle(Color.cyan.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(vm.conversation.suffix(6))) { message in
                    conversationRow(for: message)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.cyan.opacity(0.25), lineWidth: 1)
        )
        .animation(.easeInOut, value: vm.conversation)
    }

    @ViewBuilder
    private func conversationRow(for message: JarvisMessage) -> some View {
        switch message.role {
        case .user:
            messageRow(
                title: "You",
                color: .white.opacity(0.9),
                frameAlignment: .leading,
                horizontalAlignment: .leading,
                textAlignment: .leading,
                leadSpacer: false,
                trailSpacer: true,
                transitionEdge: .leading,
                message: message
            )
        case .assistant:
            messageRow(
                title: "Jarvis",
                color: .cyan,
                frameAlignment: .trailing,
                horizontalAlignment: .trailing,
                textAlignment: .trailing,
                leadSpacer: true,
                trailSpacer: false,
                transitionEdge: .trailing,
                message: message
            )
        case .system:
            messageRow(
                title: "System",
                color: .yellow.opacity(0.85),
                frameAlignment: .center,
                horizontalAlignment: .center,
                textAlignment: .center,
                leadSpacer: false,
                trailSpacer: false,
                transitionEdge: .bottom,
                message: message
            )
        }
    }

    private func messageRow(
        title: String,
        color: Color,
        frameAlignment: Alignment,
        horizontalAlignment: HorizontalAlignment,
        textAlignment: TextAlignment,
        leadSpacer: Bool,
        trailSpacer: Bool,
        transitionEdge: Edge,
        message: JarvisMessage
    ) -> some View {
        HStack {
            if trailSpacer { Spacer(minLength: 0) }
            VStack(alignment: horizontalAlignment, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.caption.smallCaps())
                        .foregroundStyle(color)
                    Text(timestamp(for: message))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.35))
                }
                Text(message.text)
                    .font(.body.weight(.medium))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(textAlignment)
            }
            if leadSpacer { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .transition(.move(edge: transitionEdge).combined(with: .opacity))
    }

    private func timestamp(for message: JarvisMessage) -> String {
        ConversationView.timeFormatter.string(from: message.timestamp)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct DiagnosticsPanel: View {
    @EnvironmentObject var vm: JarvisViewModel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Metric(icon: "bolt.circle.fill", title: "Latency", value: latencyValue)
            Metric(icon: "tray.full.fill", title: "Context", value: "\(vm.contextExchangeCount)/\(vm.conversationLimit)")
            Metric(icon: "person.crop.circle.badge.checkmark", title: "Persona", value: vm.personaDescriptor)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(18)
        .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.cyan.opacity(0.2), lineWidth: 1)
        )
    }

    private var latencyValue: String {
        if let latency = vm.responseLatency {
            return String(format: "%.2fs", latency)
        }
        return vm.isProcessing ? "…" : "—"
    }

    private struct Metric: View {
        var icon: String
        var title: String
        var value: String

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption.smallCaps())
                    .foregroundStyle(.cyan.opacity(0.8))
                Text(value)
                    .font(.subheadline.monospaced())
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
