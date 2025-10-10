import AVFoundation
import AudioToolbox
import Combine
import CoreGraphics
import Foundation
import Speech
import UIKit

@MainActor
final class JarvisViewModel: NSObject, ObservableObject {
    @Published private(set) var isListening = false
    @Published private(set) var isSpeaking = false
    @Published private(set) var isProcessing = false
    @Published var speakAmplitude: CGFloat = 0
    @Published var micAmplitude: CGFloat = 0
    @Published var showSettings = false
    @Published var showAlert = false
    @Published var alertMessage = ""

    @Published private(set) var lastUserPrompt: String?
    @Published private(set) var lastAssistantResponse: String?

    @Published private(set) var accessibilityLabel = "Activate Jarvis"
    @Published private(set) var statusHeadline: String?

    @Published private(set) var conversation: [JarvisMessage] = []
    @Published private(set) var personaPrompt: String
    @Published private(set) var conversationLimit: Int
    @Published private(set) var responseLatency: TimeInterval?

    @Published private(set) var voiceRate: Double
    @Published private(set) var voicePitch: Double
    @Published private(set) var autoResumeListening: Bool
    @Published private(set) var playLaunchChime: Bool
    @Published private(set) var verboseStatus: Bool

    let particleTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechSynthesizer = AVSpeechSynthesizer()
    private let geminiService: GeminiService

    private var cancellables = Set<AnyCancellable>()
    private var amplitudeTimer: Timer?
    private var speakingTargetAmplitude: CGFloat = 0.3

    private var transcriptBuffer = ""
    private var pendingRequestStart: Date?

    private let stateFeedbackGenerator = UINotificationFeedbackGenerator()
    private let tapFeedbackGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let quickCommandLibrary = [
        "Give me a full system diagnostic report.",
        "Summarize today's critical news.",
        "How is the weather looking for the next 8 hours?",
        "List my top three priorities for today.",
        "Remind me what meetings are on the calendar.",
        "Generate a motivational briefing.",
        "Prepare a briefing on the latest Stark Industries updates.",
        "Outline security alerts I should know about.",
        "Draft a concise response to the latest email.",
        "What's the mission status right now?"
    ]

    private enum PromptOrigin {
        case voice
        case manual
    }

    override init() {
        let defaults = UserDefaults.standard
        let storedRate = defaults.object(forKey: UserDefaultsKeys.voiceRate) as? Double ?? 0.48
        let storedPitch = defaults.object(forKey: UserDefaultsKeys.voicePitch) as? Double ?? 1.05
        let storedAutoResume = defaults.object(forKey: UserDefaultsKeys.autoResume) as? Bool ?? true
        let storedPlayChime = defaults.object(forKey: UserDefaultsKeys.playChime) as? Bool ?? true
        let storedVerbose = defaults.object(forKey: UserDefaultsKeys.verbose) as? Bool ?? true
        let storedPersona = defaults.string(forKey: UserDefaultsKeys.persona) ?? ""
        let storedConversationLimit = defaults.object(forKey: UserDefaultsKeys.conversationLimit) as? Int ?? 8

        voiceRate = storedRate
        voicePitch = storedPitch
        autoResumeListening = storedAutoResume
        playLaunchChime = storedPlayChime
        verboseStatus = storedVerbose
        personaPrompt = storedPersona
        conversationLimit = max(4, min(24, storedConversationLimit))
        responseLatency = nil

        geminiService = GeminiService(apiKeyProvider: { UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) })

        super.init()
        speechSynthesizer.delegate = self
        updateAccessibilityLabel()
        configureObservers()
        tapFeedbackGenerator.prepare()
        stateFeedbackGenerator.prepare()
        if verboseStatus {
            statusHeadline = "Systems online"
        }
    }

    var currentAmplitude: CGFloat {
        if isSpeaking { return max(0.1, speakAmplitude) }
        if isListening { return max(0.1, micAmplitude) }
        return 0.15
    }

    var waveformState: AudioWaveform.State {
        if isSpeaking { return .speaking }
        if isListening { return .listening }
        return .idle
    }

    var primarySystemImage: String {
        if isProcessing { return "hourglass" }
        if isSpeaking { return "waveform" }
        if isListening { return "mic.fill" }
        return "bolt.horizontal"
    }

    var quickCommands: [String] { quickCommandLibrary }

    var personaDescriptor: String {
        let trimmed = personaPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Default Stark protocol" }
        let snippet = trimmed.prefix(48)
        return snippet + (trimmed.count > snippet.count ? "…" : "")
    }

    var contextExchangeCount: Int {
        conversation.filter { $0.role != .system }.count / 2
    }

    var contextMemoryDescription: String {
        "\(contextExchangeCount)/\(conversationLimit) exchanges retained"
    }

    func handlePrimaryAction() {
        tapFeedbackGenerator.prepare()
        tapFeedbackGenerator.impactOccurred(intensity: 0.7)

        if isProcessing { return }

        if isSpeaking {
            stopSpeaking()
            return
        }

        if isListening {
            stopListening(userInitiated: true)
            return
        }

        Task {
            await beginListening()
        }
    }

    func sendManualPrompt(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isProcessing else { return }

        Task { [trimmed] in
            await engageJarvis(with: trimmed, origin: .manual)
        }
    }

    func handleQuickCommand(_ command: String) {
        sendManualPrompt(command)
    }

    func notifyApiKeyUpdate() {
        if verboseStatus {
            statusHeadline = "Gemini credentials updated"
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.statusHeadline = nil
            }
        }

        appendSystemMessage("Gemini API key updated successfully.")
    }

    func updateVoiceRate(_ newValue: Double) {
        voiceRate = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.voiceRate)
    }

    func updateVoicePitch(_ newValue: Double) {
        voicePitch = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.voicePitch)
    }

    func updateAutoResumeListening(_ newValue: Bool) {
        autoResumeListening = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.autoResume)
    }

    func updatePlayLaunchChime(_ newValue: Bool) {
        playLaunchChime = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.playChime)
    }

    func updateVerboseStatus(_ newValue: Bool) {
        verboseStatus = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.verbose)
    }

    func updatePersonaPrompt(_ newValue: String) {
        personaPrompt = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.persona)
    }

    func updateConversationLimit(_ newValue: Int) {
        let clamped = max(4, min(24, newValue))
        conversationLimit = clamped
        UserDefaults.standard.set(clamped, forKey: UserDefaultsKeys.conversationLimit)
        trimConversationIfNeeded()
    }

    func clearConversation() {
        lastUserPrompt = nil
        lastAssistantResponse = nil
        conversation.removeAll()
        responseLatency = nil
        pendingRequestStart = nil
    }

    private func beginListening() async {
        do {
            try await ensurePermissions()
            try startRecording()
            isListening = true
            transcriptBuffer = ""
            micAmplitude = 0
            updateStatusHeadline(with: "Listening")
            if playLaunchChime {
                playChime()
            }
        } catch {
            present(error: error)
        }
    }

    private func ensurePermissions() async throws {
        guard speechRecognizer != nil else {
            throw JarvisError.speechUnavailable
        }

        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        guard speechStatus == .authorized else {
            throw JarvisError.speechUnauthorized(status: speechStatus)
        }

        let microphoneGranted = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }

        guard microphoneGranted else {
            throw JarvisError.microphoneDenied
        }
    }

    private func startRecording() throws {
        recognitionTask?.cancel()
        recognitionTask = nil

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth, .defaultToSpeaker, .duckOthers])
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest?.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.recognitionRequest?.append(buffer)
            let amplitude = buffer.jarvisNormalizedPower
            Task { @MainActor in
                self.micAmplitude = amplitude
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest!, resultHandler: { [weak self] result, error in
            guard let self else { return }

            if let result {
                Task { @MainActor in
                    self.transcriptBuffer = result.bestTranscription.formattedString
                    self.lastUserPrompt = self.transcriptBuffer
                }

                if result.isFinal {
                    self.stopListening(userInitiated: false)
                    self.processTranscript(self.transcriptBuffer)
                }
            }

            if error != nil {
                self.stopListening(userInitiated: false)
            }
        })
    }

    private func stopListening(userInitiated: Bool) {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil

        isListening = false
        micAmplitude = 0

        if userInitiated {
            updateStatusHeadline(with: "Standby")
        }
    }

    private func engageJarvis(with prompt: String, origin: PromptOrigin) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            updateStatusHeadline(with: "Awaiting directive")
            return
        }

        if isListening {
            stopListening(userInitiated: false)
        }

        let userMessage = JarvisMessage(role: .user, text: trimmed)
        conversation.append(userMessage)
        lastUserPrompt = trimmed
        trimConversationIfNeeded()

        isProcessing = true
        responseLatency = nil
        pendingRequestStart = Date()
        updateStatusHeadline(with: statusMessage(for: origin))

        stateFeedbackGenerator.prepare()
        stateFeedbackGenerator.notificationOccurred(.warning)

        let history = historyForPrompt()

        do {
            let reply = try await geminiService.generateResponse(for: trimmed, history: history, persona: personaPrompt)
            let latency = pendingRequestStart.map { Date().timeIntervalSince($0) }
            pendingRequestStart = nil
            responseLatency = latency

            let assistantMessage = JarvisMessage(role: .assistant, text: reply)
            conversation.append(assistantMessage)
            lastAssistantResponse = reply
            trimConversationIfNeeded()

            isProcessing = false
            updateStatusHeadline(with: "Response ready")
            stateFeedbackGenerator.notificationOccurred(.success)
            speak(text: reply)
        } catch {
            pendingRequestStart = nil
            isProcessing = false
            responseLatency = nil
            stateFeedbackGenerator.notificationOccurred(.error)
            present(error: error)
        }
    }

    private func processTranscript(_ transcript: String) {
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            updateStatusHeadline(with: "Awaiting directive")
            return
        }

        Task { [trimmed] in
            await engageJarvis(with: trimmed, origin: .voice)
        }
    }

    private func speak(text: String) {
        guard !text.isEmpty else { return }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = Float(voiceRate)
        utterance.pitchMultiplier = Float(voicePitch)
        utterance.volume = 1.0

        speechSynthesizer.speak(utterance)
        isSpeaking = true
        startSpeakingAmplitudeUpdates()
    }

    private func stopSpeaking() {
        amplitudeTimer?.invalidate()
        amplitudeTimer = nil
        speakAmplitude = 0
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        updateStatusHeadline(with: "Standby")
    }

    private func historyForPrompt() -> [JarvisMessage] {
        let usableHistory = conversation.dropLast().filter { $0.role != .system }
        let maxEntries = conversationLimit * 2
        if usableHistory.count > maxEntries {
            return Array(usableHistory.suffix(maxEntries))
        }
        return Array(usableHistory)
    }

    private func trimConversationIfNeeded() {
        let maxStored = conversationLimit * 2 + 6
        if conversation.count > maxStored {
            conversation = Array(conversation.suffix(maxStored))
        }

        lastUserPrompt = conversation.last(where: { $0.role == .user })?.text
        lastAssistantResponse = conversation.last(where: { $0.role == .assistant })?.text
    }

    private func appendSystemMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let message = JarvisMessage(role: .system, text: trimmed)
        conversation.append(message)
        trimConversationIfNeeded()
    }

    private func statusMessage(for origin: PromptOrigin) -> String {
        switch origin {
        case .voice:
            return "Consulting the Stark archives"
        case .manual:
            return "Processing console directive"
        }
    }

    private func startSpeakingAmplitudeUpdates() {
        amplitudeTimer?.invalidate()
        amplitudeTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }

            let newTarget = CGFloat.random(in: 0.4...1.0)
            let smoothing: CGFloat = 0.25
            self.speakingTargetAmplitude = newTarget
            let delta = newTarget - self.speakAmplitude
            self.speakAmplitude = max(0.18, self.speakAmplitude + delta * smoothing)
        }
    }

    private func updateAccessibilityLabel() {
        if isProcessing {
            accessibilityLabel = "Jarvis is processing"
        } else if isSpeaking {
            accessibilityLabel = "Jarvis is speaking. Double tap to interrupt."
        } else if isListening {
            accessibilityLabel = "Jarvis is listening. Double tap to stop."
        } else {
            accessibilityLabel = "Activate Jarvis"
        }
    }

    private func updateStatusHeadline(with text: String) {
        guard verboseStatus else { return }
        statusHeadline = text
    }

    private func present(error: Error) {
        let message = error.localizedDescription
        alertMessage = message
        showAlert = true
        appendSystemMessage(message)
        updateStatusHeadline(with: "Standby")
    }

    private func configureObservers() {
        $isListening
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in self?.updateAccessibilityLabel() }
            }
            .store(in: &cancellables)

        $isSpeaking
            .dropFirst()
            .sink { [weak self] newValue in
                Task { @MainActor in
                    self?.updateAccessibilityLabel()
                    if newValue == false, self?.autoResumeListening == true {
                        self?.handleAutoResume()
                    }
                }
            }
            .store(in: &cancellables)

        $isProcessing
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in self?.updateAccessibilityLabel() }
            }
            .store(in: &cancellables)
    }

    private func handleAutoResume() {
        guard autoResumeListening, !isProcessing, !isListening else { return }
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            await beginListening()
        }
    }

    private func playChime() {
        AudioServicesPlaySystemSound(1113)
    }
}

extension JarvisViewModel: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        amplitudeTimer?.invalidate()
        amplitudeTimer = nil
        speakAmplitude = 0
        isSpeaking = false
        updateStatusHeadline(with: autoResumeListening ? "Awaiting directive" : "Standby")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        amplitudeTimer?.invalidate()
        amplitudeTimer = nil
        speakAmplitude = 0
        isSpeaking = false
        updateStatusHeadline(with: "Standby")
    }
}

private extension AVAudioPCMBuffer {
    var jarvisNormalizedPower: CGFloat {
        guard let channelData = floatChannelData?.pointee else { return 0 }
        let channelDataArray = Array(UnsafeBufferPointer(start: channelData, count: Int(frameLength)))
        let rms = sqrt(channelDataArray.map { $0 * $0 }.reduce(0, +) / Float(frameLength))
        guard rms.isFinite else { return 0 }
        let avgPower = 20 * log10(rms)
        let minDb: Float = -80
        let clamped = max(minDb, avgPower)
        return CGFloat((clamped + abs(minDb)) / abs(minDb))
    }
}
