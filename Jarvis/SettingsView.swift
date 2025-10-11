import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: JarvisViewModel
    @State private var apiKey: String = UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) ?? ""
    @State private var isApiKeySecure = true
    @State private var selectedTab: SettingsTab

    init(initialTab: SettingsTab = .systems) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 20) {
                    TabSelector(selectedTab: $selectedTab)

                    Divider().overlay(Color.cyan.opacity(0.35))

                    Group {
                        switch selectedTab {
                        case .systems:
                            SystemsConsole()
                                .environmentObject(vm)
                        case .security:
                            SecurityConsole(apiKey: $apiKey, isApiKeySecure: $isApiKeySecure)
                                .environmentObject(vm)
                        case .personality:
                            PersonalityConsole()
                                .environmentObject(vm)
                        case .integrations:
                            IntegrationsConsole()
                                .environmentObject(vm)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .trailing)))

                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(28)
        .frame(maxWidth: 640)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 32)
                .stroke(Color.cyan.opacity(0.35), lineWidth: 1.5)
        )
        .onAppear {
            apiKey = UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) ?? ""
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Control Room")
                    .font(.title.weight(.heavy))
                    .foregroundStyle(.cyan)
                Text(selectedTab.tagline)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: close) {
                Image(systemName: "xmark.circle.fill")
                    .imageScale(.large)
                    .foregroundStyle(.cyan)
                    .shadow(color: .cyan.opacity(0.5), radius: 8)
            }
            .buttonStyle(.plain)
        }
    }

    private func close() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            vm.showSettings = false
        }
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case systems
    case security
    case personality
    case integrations

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systems: return "Systems"
        case .security: return "Security"
        case .personality: return "Personality"
        case .integrations: return "Integrations"
        }
    }

    var icon: String {
        switch self {
        case .systems: return "cpu"
        case .security: return "lock.shield"
        case .personality: return "face.smiling"
        case .integrations: return "wave.3.right"
        }
    }

    var tagline: String {
        switch self {
        case .systems: return "Monitor, calibrate, and sustain Jarvis' core systems."
        case .security: return "Manage credentials, safeguards, and data hygiene."
        case .personality: return "Tune Jarvis' voiceprint and conversational persona."
        case .integrations: return "Configure speech, memory, and data routing preferences."
        }
    }
}

private struct TabSelector: View {
    @Binding var selectedTab: SettingsTab

    var body: some View {
        HStack(spacing: 14) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tab.icon)
                        Text(tab.title.uppercased())
                            .font(.caption.smallCaps())
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity)
                    .background(selectedTab == tab ? Color.cyan.opacity(0.25) : Color.black.opacity(0.35), in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.cyan.opacity(selectedTab == tab ? 0.6 : 0.2), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct SystemsConsole: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("System Readiness")
                .font(.headline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(vm.readinessStatuses) { status in
                    StatusRow(status: status)
                }
            }

            Divider().overlay(Color.cyan.opacity(0.2))

            VStack(alignment: .leading, spacing: 14) {
                Toggle("Auto resume listening", isOn: Binding(get: { vm.autoResumeListening }, set: { vm.updateAutoResumeListening($0) }))
                Toggle("Play launch chime", isOn: Binding(get: { vm.playLaunchChime }, set: { vm.updatePlayLaunchChime($0) }))
                Toggle("Verbose status updates", isOn: Binding(get: { vm.verboseStatus }, set: { vm.updateVerboseStatus($0) }))
            }
            .toggleStyle(.switch)
        }
    }
}

private struct SecurityConsole: View {
    @EnvironmentObject private var vm: JarvisViewModel
    @Binding var apiKey: String
    @Binding var isApiKeySecure: Bool

    var body: some View {
        let provider = vm.selectedModelProvider
        VStack(alignment: .leading, spacing: 18) {
            Text("\(provider.displayName) Credentials")
                .font(.headline)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Group {
                    if isApiKeySecure {
                        SecureField("Enter your API key", text: $apiKey)
                    } else {
                        TextField("Enter your API key", text: $apiKey)
                    }
                }
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

                Button { isApiKeySecure.toggle() } label: {
                    Image(systemName: isApiKeySecure ? "eye.slash" : "eye")
                        .foregroundStyle(.cyan)
                }
            }

            Button {
                saveApiKey()
            } label: {
                Label("Save Key", systemImage: "checkmark.seal.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)

            Text("Provide your \(provider.apiKeyDisplayName) to enable responses.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Divider().overlay(Color.cyan.opacity(0.2))

            VStack(alignment: .leading, spacing: 12) {
                Text("Data Hygiene")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Button(role: .destructive) {
                    vm.clearConversation()
                } label: {
                    Label("Clear Conversation Memory", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                if !vm.conversationEntries.isEmpty {
                    Text("Currently retaining \(vm.conversationEntries.count) messages across \(vm.contextLimit) turns.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func saveApiKey() {
        UserDefaults.standard.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: UserDefaultsKeys.apiKey)
        vm.notifyApiKeyUpdate()
    }
}

private struct PersonalityConsole: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Voice Presets")
                .font(.headline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(JarvisViewModel.VoicePersonaPreset.allCases) { preset in
                    Button {
                        vm.applyVoicePreset(preset)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: vm.activeVoicePreset == preset ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(preset.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.cyan)
                                Text(preset.detail)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Color.cyan.opacity(0.2))

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Speech Rate")
                    Spacer()
                    Text(String(format: "%.2f", vm.voiceRate))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { vm.voiceRate }, set: { vm.updateVoiceRate($0) }), in: 0.35...0.65, step: 0.01)
                    .tint(.cyan)

                HStack {
                    Text("Pitch")
                    Spacer()
                    Text(String(format: "%.2f", vm.voicePitch))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { vm.voicePitch }, set: { vm.updateVoicePitch($0) }), in: 0.6...1.6, step: 0.02)
                    .tint(.cyan)
            }

            Text("Adjusting sliders will disengage preset alignment.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct IntegrationsConsole: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Intelligence Engine")
                .font(.headline)
                .foregroundStyle(.secondary)

            Picker("Conversational model", selection: Binding(get: { vm.selectedModelProvider }, set: { vm.updateModelProvider(to: $0) })) {
                ForEach(JarvisViewModel.LanguageModelProvider.allCases) { provider in
                    Text(provider.displayName).tag(provider)
                }
            }
            .pickerStyle(.segmented)

            Text(vm.selectedModelProvider.integrationDetail)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Divider().overlay(Color.cyan.opacity(0.2))

            Text("Speech & Locale")
                .font(.headline)
                .foregroundStyle(.secondary)

            Picker("Listening language", selection: Binding(get: { vm.selectedSpeechLocale }, set: { vm.updateSpeechLocale(to: $0) })) {
                ForEach(vm.availableSpeechLocales) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.menu)

            Text("Jarvis will listen and speak using \(vm.selectedSpeechLocale.displayName).")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Divider().overlay(Color.cyan.opacity(0.2))

            VStack(alignment: .leading, spacing: 12) {
                Text("Conversation Memory")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Stepper(value: Binding(get: { vm.contextLimit }, set: { vm.updateConversationLimit($0) }), in: 2...12) {
                    Text("Retain \(vm.contextLimit) turns of dialog")
                }
                .accessibilityLabel("Conversation memory limit")

                if let latency = vm.lastResponseLatency {
                    Text("Latest response latency: \(latency, format: .number.precision(.fractionLength(2)))s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct StatusRow: View {
    let status: JarvisViewModel.ReadinessStatus

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle()
                .fill(status.accentColor)
                .frame(width: 10, height: 10)
                .shadow(color: status.accentColor.opacity(0.6), radius: 4)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(status.label)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(status.statusLabel.uppercased())
                        .font(.caption.smallCaps())
                        .foregroundStyle(status.accentColor)
                }

                if !status.detail.isEmpty {
                    Text(status.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(status.accentColor.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(status.label) status \(status.statusLabel)")
        .accessibilityValue(status.detail)
    }
}

#Preview("Systems", traits: .device("iPhone 15 Pro")) {
    SettingsView(initialTab: .systems)
        .environmentObject(JarvisViewModel())
}

#Preview("Security", traits: .device("iPhone 15 Pro")) {
    SettingsView(initialTab: .security)
        .environmentObject(JarvisViewModel())
}

#Preview("Personality", traits: .device("iPhone 15 Pro")) {
    SettingsView(initialTab: .personality)
        .environmentObject(JarvisViewModel())
}

#Preview("Integrations", traits: .device("iPhone 15 Pro")) {
    SettingsView(initialTab: .integrations)
        .environmentObject(JarvisViewModel())
}
