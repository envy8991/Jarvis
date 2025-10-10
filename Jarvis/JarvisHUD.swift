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
            if let prompt = vm.lastUserPrompt, !prompt.isEmpty {
                conversationRow(title: "You", text: prompt, alignment: .leading, color: .white.opacity(0.9))
            }

            if let response = vm.lastAssistantResponse, !response.isEmpty {
                conversationRow(title: "Jarvis", text: response, alignment: .trailing, color: .cyan.opacity(0.9))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.cyan.opacity(0.25), lineWidth: 1)
        )
        .animation(.easeInOut, value: vm.lastUserPrompt)
        .animation(.easeInOut, value: vm.lastAssistantResponse)
    }

    private func conversationRow(title: String, text: String, alignment: HorizontalAlignment, color: Color) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(title)
                .font(.caption.smallCaps())
                .foregroundStyle(color)
            Text(text)
                .font(.body.weight(.medium))
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
        .transition(.move(edge: alignment == .leading ? .leading : .trailing).combined(with: .opacity))
    }
}
