import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: JarvisViewModel
    @State private var apiKey: String = UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) ?? ""
    @State private var isApiKeySecure = true

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Jarvis Control Room")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(.cyan)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .imageScale(.large)
                        .foregroundStyle(.cyan)
                }
                .buttonStyle(.plain)
            }

            Divider().overlay(Color.cyan.opacity(0.4))

            VStack(alignment: .leading, spacing: 12) {
                Text("Gemini API Key")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                HStack {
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

                    Button {
                        isApiKeySecure.toggle()
                    } label: {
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
            }

            VStack(alignment: .leading, spacing: 16) {
                Text("Voice Personality")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Speech Rate")
                        Spacer()
                        Text(String(format: "%.2f", vm.voiceRate))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(get: { vm.voiceRate }, set: { vm.updateVoiceRate($0) }), in: 0.35...0.65, step: 0.01)
                        .tint(.cyan)
                }

                VStack(alignment: .leading, spacing: 6) {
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

                Toggle("Auto resume listening", isOn: Binding(get: { vm.autoResumeListening }, set: { vm.updateAutoResumeListening($0) }))
                    .toggleStyle(.switch)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Speech & Memory")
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

                Stepper(value: Binding(get: { vm.contextLimit }, set: { vm.updateConversationLimit($0) }), in: 2...12) {
                    Text("Conversation memory: \(vm.contextLimit) turns")
                }
                .accessibilityLabel("Conversation memory limit")

                if !vm.conversationEntries.isEmpty {
                    Text("Currently retaining \(vm.conversationEntries.count) messages.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("System")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Toggle("Play launch chime", isOn: Binding(get: { vm.playLaunchChime }, set: { vm.updatePlayLaunchChime($0) }))
                Toggle("Verbose status updates", isOn: Binding(get: { vm.verboseStatus }, set: { vm.updateVerboseStatus($0) }))

                Button(role: .destructive) {
                    vm.clearConversation()
                } label: {
                    Label("Clear Conversation", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 500)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .stroke(Color.cyan.opacity(0.35), lineWidth: 1.5)
        )
        .onAppear {
            apiKey = UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) ?? ""
        }
    }

    private func close() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            vm.showSettings = false
        }
    }

    private func saveApiKey() {
        UserDefaults.standard.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: UserDefaultsKeys.apiKey)
        vm.notifyApiKeyUpdate()
    }
}
