import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: JarvisViewModel
    @State private var apiKey: String = UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) ?? ""
    @State private var isApiKeySecure = true
    @State private var personaDraft: String = UserDefaults.standard.string(forKey: UserDefaultsKeys.persona) ?? ""
    @State private var manualPrompt: String = ""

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

            VStack(alignment: .leading, spacing: 12) {
                Text("Persona Programming")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                TextEditor(text: $personaDraft)
                    .frame(minHeight: 120)
                    .padding(12)
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.cyan.opacity(0.25), lineWidth: 1)
                    )

                HStack {
                    Label("Current descriptor", systemImage: "sparkles")
                        .font(.caption.smallCaps())
                        .foregroundStyle(.cyan.opacity(0.8))
                    Spacer()
                    Text(vm.personaDescriptor)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }

                Button {
                    vm.updatePersonaPrompt(personaDraft)
                } label: {
                    Label("Commit Persona", systemImage: "memorychip")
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

            VStack(alignment: .leading, spacing: 16) {
                Text("Quick Directives")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                    ForEach(vm.quickCommands, id: \.self) { command in
                        Button {
                            vm.handleQuickCommand(command)
                        } label: {
                            Text(command)
                                .font(.footnote.weight(.medium))
                                .multilineTextAlignment(.leading)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        .tint(.cyan)
                        .disabled(vm.isProcessing)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Console Command")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    TextField("Type a directive for Jarvis", text: $manualPrompt)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.sentences)
                        .onSubmit(sendManualPrompt)

                    Button(action: sendManualPrompt) {
                        Image(systemName: "paperplane.fill")
                            .foregroundStyle(.black)
                            .padding(10)
                            .background(vm.isProcessing ? Color.gray.opacity(0.4) : Color.cyan, in: Circle())
                    }
                    .disabled(manualPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isProcessing)
                }

                if let latency = vm.responseLatency {
                    Text("Last response latency: \(String(format: "%.2f", latency))s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else if vm.isProcessing {
                    Text("Processing directive…")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("System")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Toggle("Play launch chime", isOn: Binding(get: { vm.playLaunchChime }, set: { vm.updatePlayLaunchChime($0) }))
                Toggle("Verbose status updates", isOn: Binding(get: { vm.verboseStatus }, set: { vm.updateVerboseStatus($0) }))

                Stepper(value: Binding(get: { vm.conversationLimit }, set: { vm.updateConversationLimit($0) }), in: 4...24) {
                    Label(vm.contextMemoryDescription, systemImage: "internaldrive")
                        .font(.footnote.monospaced())
                }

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
            personaDraft = vm.personaPrompt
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

    private func sendManualPrompt() {
        let trimmed = manualPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        vm.sendManualPrompt(trimmed)
        manualPrompt = ""
    }
}
