import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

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
                            .frame(maxWidth: 560)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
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
    @State private var manualPrompt: String = ""
    @FocusState private var isPromptFocused: Bool

    var body: some View {
        VStack(spacing: 16) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if vm.conversationEntries.isEmpty {
                            Text("Awaiting your first directive.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 32)
                        } else {
                            ForEach(vm.conversationEntries) { entry in
                                ConversationRow(entry: entry)
                                    .transition(.move(edge: entry.role == .user ? .leading : .trailing).combined(with: .opacity))
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .onChange(of: vm.conversationEntries.last?.id) { id in
                    guard let id else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(id, anchor: .bottom)
                    }
                }
                .onAppear {
                    if let id = vm.conversationEntries.last?.id {
                        proxy.scrollTo(id, anchor: .bottom)
                    }
                }
            }

            if let latency = vm.lastResponseLatency {
                Text("Response latency: \(latency, format: .number.precision(.fractionLength(2)))s")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity)
            }

            HStack(spacing: 12) {
                TextField("Type a directive for Jarvis", text: $manualPrompt, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .disabled(vm.isProcessing)
                    .focused($isPromptFocused)
                    .submitLabel(.send)
                    .onSubmit(sendManualPrompt)

                Button(action: sendManualPrompt) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .padding(10)
                        .background(Capsule().fill(Color.cyan.opacity(canSendPrompt ? 0.35 : 0.12)))
                }
                .buttonStyle(.plain)
                .disabled(!canSendPrompt)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.cyan.opacity(0.25), lineWidth: 1)
        )
        .animation(.easeInOut, value: vm.conversationEntries)
        .animation(.easeInOut, value: vm.lastResponseLatency)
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

private struct ConversationRow: View {
    let entry: ConversationEntry

    var body: some View {
        VStack(alignment: stackAlignment, spacing: 6) {
            Text(headerTitle)
                .font(.caption.smallCaps())
                .foregroundStyle(roleColor.opacity(0.9))

            Text(entry.text)
                .font(.body.weight(.medium))
                .foregroundStyle(roleColor)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
                .padding(12)
                .background(roleColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text(entry.timestamp, style: .time)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                copyToPasteboard(entry.text)
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
        }
    }

    private var stackAlignment: HorizontalAlignment {
        switch entry.role {
        case .user: return .leading
        case .assistant: return .trailing
        case .system: return .center
        }
    }

    private var frameAlignment: Alignment {
        switch entry.role {
        case .user: return .leading
        case .assistant: return .trailing
        case .system: return .center
        }
    }

    private var headerTitle: String {
        switch entry.role {
        case .user: return "You"
        case .assistant: return "Jarvis"
        case .system: return "System"
        }
    }

    private var roleColor: Color {
        switch entry.role {
        case .user: return .white
        case .assistant: return .cyan
        case .system: return .yellow
        }
    }

    private func copyToPasteboard(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}
