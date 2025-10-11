import AVFoundation
import AudioToolbox
import Combine
import CoreGraphics
import Foundation
import Speech
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class JarvisViewModel: NSObject, ObservableObject {
    struct LocaleOption: Identifiable, Equatable, Hashable {
        let id: String
        let displayName: String
        let locale: Locale
    }

    enum VoicePersonaPreset: String, CaseIterable, Identifiable {
        case tactician
        case confidant
        case sentinel

        var id: String { rawValue }

        var title: String {
            switch self {
            case .tactician: return "Tactician"
            case .confidant: return "Confidant"
            case .sentinel: return "Sentinel"
            }
        }

        var detail: String {
            switch self {
            case .tactician: return "Measured and precise delivery for mission briefings."
            case .confidant: return "Warm cadence ideal for operator collaboration."
            case .sentinel: return "Commanding tone optimized for alert scenarios."
            }
        }

        var rate: Double {
            switch self {
            case .tactician: return 0.46
            case .confidant: return 0.5
            case .sentinel: return 0.42
            }
        }

        var pitch: Double {
            switch self {
            case .tactician: return 1.05
            case .confidant: return 1.2
            case .sentinel: return 0.9
            }
        }
    }

    enum MissionPhase: String, CaseIterable, Identifiable {
        case standby
        case listening
        case analyzing
        case responding

        var id: String { rawValue }

        var displayTitle: String {
            switch self {
            case .standby: return "STANDBY"
            case .listening: return "LISTENING"
            case .analyzing: return "ANALYZING"
            case .responding: return "RESPONDING"
            }
        }

        var statusHeadline: String {
            switch self {
            case .standby: return "Systems steady"
            case .listening: return "Awaiting directive"
            case .analyzing: return "Running diagnostics"
            case .responding: return "Deploying response"
            }
        }
    }

    private enum PromptSource: Equatable {
        case voice
        case manual
    }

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

    @Published private(set) var accessibilityStatusLabel = "Activate Jarvis"
    @Published private(set) var statusHeadline: String?
    @Published private(set) var missionPhase: MissionPhase
    @Published private(set) var speechAuthorizationStatus: SFSpeechRecognizerAuthorizationStatus
    @Published private(set) var microphonePermissionStatus: AVAudioSession.RecordPermission
    @Published private(set) var apiKeyConfigured: Bool
    @Published private(set) var speechRecognizerAvailable: Bool
    @Published private(set) var activeVoicePreset: VoicePersonaPreset?

    @Published private(set) var voiceRate: Double
    @Published private(set) var voicePitch: Double
    @Published private(set) var autoResumeListening: Bool
    @Published private(set) var playLaunchChime: Bool
    @Published private(set) var verboseStatus: Bool
    @Published private(set) var conversationEntries: [ConversationEntry]
    @Published private(set) var contextLimit: Int
    @Published private(set) var selectedSpeechLocale: LocaleOption
    @Published private(set) var lastResponseLatency: TimeInterval?

    private var speechRecognizer: SFSpeechRecognizer?
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechSynthesizer = AVSpeechSynthesizer()
    private let geminiService: GeminiService

    private var cancellables = Set<AnyCancellable>()
    private var amplitudeTimer: Timer?

    private let conversationStore = ConversationStore()
    private let systemPrompt = "You are J.A.R.V.I.S., a precise and proactive AI assistant. Respond succinctly, offer next steps unprompted, and maintain a professional yet warm tone."
    private let maxContextLimit = 12
    private var availableLocales: [LocaleOption]

    private var transcriptBuffer = ""
    override init() {
        let defaults = UserDefaults.standard
        let storedRate = defaults.object(forKey: UserDefaultsKeys.voiceRate) as? Double ?? 0.48
        let storedPitch = defaults.object(forKey: UserDefaultsKeys.voicePitch) as? Double ?? 1.05
        let storedAutoResume = defaults.object(forKey: UserDefaultsKeys.autoResume) as? Bool ?? true
        let storedPlayChime = defaults.object(forKey: UserDefaultsKeys.playChime) as? Bool ?? true
        let storedVerbose = defaults.object(forKey: UserDefaultsKeys.verbose) as? Bool ?? true
        let storedLimit = defaults.object(forKey: UserDefaultsKeys.conversationLimit) as? Int ?? 6

        missionPhase = .standby

        _speechAuthorizationStatus = Published(initialValue: SFSpeechRecognizer.authorizationStatus())
        _microphonePermissionStatus = Published(initialValue: AVAudioSession.sharedInstance().recordPermission)
        _apiKeyConfigured = Published(initialValue: false)
        _speechRecognizerAvailable = Published(initialValue: true)

        let storedPreset: VoicePersonaPreset?
        if let storedPresetRaw = defaults.string(forKey: UserDefaultsKeys.voicePreset),
           let preset = VoicePersonaPreset(rawValue: storedPresetRaw) {
            storedPreset = preset
        } else {
            storedPreset = nil
        }

        var resolvedVoiceRate = storedRate
        var resolvedVoicePitch = storedPitch
        if let preset = storedPreset {
            resolvedVoiceRate = preset.rate
            resolvedVoicePitch = preset.pitch
            defaults.set(preset.rate, forKey: UserDefaultsKeys.voiceRate)
            defaults.set(preset.pitch, forKey: UserDefaultsKeys.voicePitch)
        }
        _activeVoicePreset = Published(initialValue: storedPreset)
        voiceRate = resolvedVoiceRate
        voicePitch = resolvedVoicePitch
        autoResumeListening = storedAutoResume
        playLaunchChime = storedPlayChime
        verboseStatus = storedVerbose
        contextLimit = max(2, min(storedLimit, maxContextLimit))

        let storedLocaleIdentifier = defaults.string(forKey: UserDefaultsKeys.localeIdentifier) ?? Locale.current.identifier
        availableLocales = JarvisViewModel.buildLocaleOptions()
        let resolvedLocale = availableLocales.first(where: { $0.id == storedLocaleIdentifier }) ?? JarvisViewModel.resolveDefaultLocale(from: availableLocales)
        selectedSpeechLocale = resolvedLocale
        if let recognizer = SFSpeechRecognizer(locale: resolvedLocale.locale) {
            speechRecognizer = recognizer
            speechRecognizerAvailable = recognizer.isAvailable
            recognizer.delegate = self
        } else {
            speechRecognizer = nil
            speechRecognizerAvailable = false
        }

        conversationEntries = conversationStore.load()

        let apiKeyKey = UserDefaultsKeys.apiKey
        geminiService = GeminiService(apiKeyProvider: { UserDefaults.standard.string(forKey: apiKeyKey) })

        super.init()

        trimConversationIfNeeded()
        refreshApiKeyConfigured()
        if let lastUser = conversationEntries.last(where: { $0.role == .user }) {
            lastUserPrompt = lastUser.text
        }
        if let lastAssistant = conversationEntries.last(where: { $0.role == .assistant }) {
            lastAssistantResponse = lastAssistant.text
        }

        speechSynthesizer.delegate = self
        updateAccessibilityLabel()
        configureObservers()
        updateMissionPhase(.standby, headlineOverride: verboseStatus ? "Systems online" : nil)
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

    var systemStatusDescriptor: String {
        if !apiKeyConfigured { return "Credentials needed" }
        if !speechRecognizerAvailable { return "Speech engine offline" }

        switch speechAuthorizationStatus {
        case .authorized:
            break
        case .denied:
            return "Speech access denied"
        case .restricted:
            return "Speech access restricted"
        case .notDetermined:
            return "Speech permission pending"
        @unknown default:
            return "Speech status unknown"
        }

        switch microphonePermissionStatus {
        case .granted:
            break
        case .denied:
            return "Microphone access denied"
        case .undetermined:
            return "Microphone permission pending"
        @unknown default:
            return "Microphone status unknown"
        }

        return "Operational"
    }

    var systemReady: Bool {
        apiKeyConfigured &&
        speechRecognizerAvailable &&
        speechAuthorizationStatus == .authorized &&
        microphonePermissionStatus == .granted
    }

    var speechAuthorizationLabel: String {
        switch speechAuthorizationStatus {
        case .authorized: return "Authorized"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Pending"
        @unknown default: return "Unknown"
        }
    }

    var speechAuthorizationTint: Color {
        switch speechAuthorizationStatus {
        case .authorized: return .green
        case .denied: return .red
        case .restricted: return .orange
        case .notDetermined: return .yellow
        @unknown default: return .gray
        }
    }

    var microphonePermissionLabel: String {
        switch microphonePermissionStatus {
        case .granted: return "Granted"
        case .denied: return "Denied"
        case .undetermined: return "Pending"
        @unknown default: return "Unknown"
        }
    }

    var microphonePermissionTint: Color {
        switch microphonePermissionStatus {
        case .granted: return .green
        case .denied: return .red
        case .undetermined: return .yellow
        @unknown default: return .gray
        }
    }

    var availableSpeechLocales: [LocaleOption] {
        availableLocales
    }

    func handlePrimaryAction() {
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

    func notifyApiKeyUpdate() {
        guard verboseStatus else { return }
        statusHeadline = "Gemini credentials updated"
        refreshApiKeyConfigured()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.statusHeadline = nil
        }
    }

    private func refreshApiKeyConfigured() {
        let storedKey = UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        apiKeyConfigured = !storedKey.isEmpty
    }

    func updateVoiceRate(_ newValue: Double) {
        voiceRate = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.voiceRate)
        activeVoicePreset = nil
        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.voicePreset)
    }

    func updateVoicePitch(_ newValue: Double) {
        voicePitch = newValue
        UserDefaults.standard.set(newValue, forKey: UserDefaultsKeys.voicePitch)
        activeVoicePreset = nil
        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.voicePreset)
    }

    func applyVoicePreset(_ preset: VoicePersonaPreset) {
        voiceRate = preset.rate
        voicePitch = preset.pitch
        activeVoicePreset = preset
        UserDefaults.standard.set(preset.rate, forKey: UserDefaultsKeys.voiceRate)
        UserDefaults.standard.set(preset.pitch, forKey: UserDefaultsKeys.voicePitch)
        UserDefaults.standard.set(preset.rawValue, forKey: UserDefaultsKeys.voicePreset)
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
        if newValue {
            updateMissionPhase(missionPhase)
        } else {
            statusHeadline = nil
        }
    }

    func updateConversationLimit(_ newValue: Int) {
        let clamped = max(2, min(newValue, maxContextLimit))
        contextLimit = clamped
        UserDefaults.standard.set(clamped, forKey: UserDefaultsKeys.conversationLimit)
        trimConversationIfNeeded()
    }

    func updateSpeechLocale(to option: LocaleOption) {
        guard option != selectedSpeechLocale else { return }
        if isListening {
            stopListening(userInitiated: true)
        }
        selectedSpeechLocale = option
        UserDefaults.standard.set(option.id, forKey: UserDefaultsKeys.localeIdentifier)
        if let recognizer = SFSpeechRecognizer(locale: option.locale) {
            speechRecognizer = recognizer
            speechRecognizerAvailable = recognizer.isAvailable
            recognizer.delegate = self
        } else {
            speechRecognizer = nil
            speechRecognizerAvailable = false
            present(error: JarvisError.speechUnavailable)
        }
    }

    func submitManualPrompt(_ prompt: String) {
        stopListening(userInitiated: true)
        handlePrompt(prompt, source: .manual)
    }

    func requestMissionBrief() {
        submitManualPrompt("Provide a tactical mission briefing summarizing objectives and outstanding follow-ups from our current conversation.")
    }

    func requestThreatHighlights() {
        submitManualPrompt("Identify any threats, risks, or anomalies mentioned so far and recommend countermeasures.")
    }

    func requestSummary() {
        submitManualPrompt("Deliver a succinct debrief of the most recent exchange and outline recommended next actions.")
    }

    func clearConversation() {
        lastUserPrompt = nil
        lastAssistantResponse = nil
        conversationEntries.removeAll()
        lastResponseLatency = nil
        conversationStore.clear()
    }

    private func beginListening() async {
        do {
            try await ensurePermissions()
            try startRecording()
            isListening = true
            transcriptBuffer = ""
            micAmplitude = 0
            updateMissionPhase(.listening, headlineOverride: "Listening")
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
        speechAuthorizationStatus = speechStatus

        guard speechStatus == .authorized else {
            throw JarvisError.speechUnauthorized(status: speechStatus)
        }

        let microphoneGranted = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }

        microphonePermissionStatus = microphoneGranted ? .granted : .denied

        guard microphoneGranted else {
            throw JarvisError.microphoneDenied
        }
    }

    private func startRecording() throws {
        recognitionTask?.cancel()
        recognitionTask = nil

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.allowBluetoothHFP, .defaultToSpeaker, .duckOthers]
        )
        try audioSession.setActive(true, options: [.notifyOthersOnDeactivation])

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.recognitionRequest?.append(buffer)
            let amplitude = buffer.jarvisNormalizedPower
            Task { @MainActor in
                self.updateMicAmplitude(with: amplitude)
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            cleanupRecognitionResources()
            deactivateAudioSession()
            throw error
        }

        recognitionTask = speechRecognizer?.recognitionTask(with: request, resultHandler: { [weak self] result, error in
            guard let self else { return }

            if let result {
                Task { @MainActor in
                    self.transcriptBuffer = result.bestTranscription.formattedString
                    self.lastUserPrompt = self.transcriptBuffer
                }

                if result.isFinal {
                    self.stopListening(userInitiated: false)
                    self.handlePrompt(self.transcriptBuffer, source: .voice)
                }
            }

            if error != nil {
                self.stopListening(userInitiated: false)
            }
        })
    }

    private func updateMicAmplitude(with newValue: CGFloat) {
        let clamped = max(0, min(1, newValue))
        micAmplitude = micAmplitude * 0.75 + clamped * 0.25
    }

    private func stopListening(userInitiated: Bool) {
        cleanupRecognitionResources()
        deactivateAudioSession()
        isListening = false
        micAmplitude = 0

        if userInitiated {
            updateMissionPhase(.standby, headlineOverride: "Standby")
        }
    }

    private func cleanupRecognitionResources() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
    }

    private func deactivateAudioSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func handlePrompt(_ rawPrompt: String, source: PromptSource) {
        let trimmed = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            updateMissionPhase(.standby, headlineOverride: "Awaiting directive")
            return
        }

        stopSpeaking()
        let history = conversationContext()
        registerUserMessage(trimmed)

        isProcessing = true
        let statusText = source == .manual ? "Processing manual directive" : "Consulting the Stark archives"
        updateMissionPhase(.analyzing, headlineOverride: statusText)

        Task {
            let start = Date()
            do {
                let reply = try await geminiService.generateResponse(for: trimmed, history: history, systemPrompt: systemPrompt)
                await MainActor.run {
                    self.registerAssistantMessage(reply)
                    self.isProcessing = false
                    self.lastResponseLatency = Date().timeIntervalSince(start)
                    self.updateMissionPhase(.responding, headlineOverride: "Response ready")
                    self.speak(text: reply)
                }
            } catch {
                await MainActor.run {
                    self.isProcessing = false
                    self.lastResponseLatency = nil
                    self.present(error: error)
                }
            }
        }
    }

    private func conversationContext() -> [GeminiService.Message] {
        let relevantEntries = conversationEntries.suffix(contextLimit * 2)
        return relevantEntries.map { entry in
            switch entry.role {
            case .assistant:
                return GeminiService.Message(role: .model, text: entry.text)
            case .user:
                return GeminiService.Message(role: .user, text: entry.text)
            case .system:
                return GeminiService.Message(role: .system, text: entry.text)
            }
        }
    }

    private func registerUserMessage(_ text: String) {
        lastUserPrompt = text
        appendConversationEntry(ConversationEntry(role: .user, text: text))
    }

    private func registerAssistantMessage(_ text: String) {
        lastAssistantResponse = text
        appendConversationEntry(ConversationEntry(role: .assistant, text: text))
    }

    private func appendConversationEntry(_ entry: ConversationEntry) {
        conversationEntries.append(entry)
        trimConversationIfNeeded()
        conversationStore.save(conversationEntries)
    }

    private func trimConversationIfNeeded() {
        let maxEntries = contextLimit * 2
        if conversationEntries.count > maxEntries {
            conversationEntries = Array(conversationEntries.suffix(maxEntries))
        }
    }

    private func speak(text: String) {
        guard !text.isEmpty else { return }

        let utterance = AVSpeechUtterance(string: text)
        let preferredVoice = AVSpeechSynthesisVoice(language: selectedSpeechLocale.id)
        utterance.voice = preferredVoice ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = Float(voiceRate)
        utterance.pitchMultiplier = Float(voicePitch)
        utterance.volume = 1.0

        updateMissionPhase(.responding, headlineOverride: "Responding")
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
        updateMissionPhase(.standby, headlineOverride: "Standby")
    }

    private func startSpeakingAmplitudeUpdates() {
        amplitudeTimer?.invalidate()
        amplitudeTimer = Timer.scheduledTimer(
            timeInterval: 0.05,
            target: self,
            selector: #selector(handleAmplitudeTimer(_:)),
            userInfo: nil,
            repeats: true
        )
    }

    private func updateAccessibilityLabel() {
        if isProcessing {
            accessibilityStatusLabel = "Jarvis is processing"
        } else if isSpeaking {
            accessibilityStatusLabel = "Jarvis is speaking. Double tap to interrupt."
        } else if isListening {
            accessibilityStatusLabel = "Jarvis is listening. Double tap to stop."
        } else {
            accessibilityStatusLabel = "Activate Jarvis"
        }
    }

    @objc private func handleAmplitudeTimer(_ timer: Timer) {
        let random = CGFloat.random(in: 0.35...1.0)
        speakAmplitude = speakAmplitude * 0.6 + random * 0.4
    }

    private func updateStatusHeadline(with text: String) {
        guard verboseStatus else { return }
        statusHeadline = text
    }

    private func updateMissionPhase(_ newPhase: MissionPhase, headlineOverride: String? = nil) {
        missionPhase = newPhase
        guard verboseStatus else { return }
        if let override = headlineOverride {
            statusHeadline = override
        } else {
            statusHeadline = newPhase.statusHeadline
        }
    }

    private func recalculateMissionPhase() {
        if isProcessing {
            updateMissionPhase(.analyzing)
        } else if isSpeaking {
            updateMissionPhase(.responding)
        } else if isListening {
            updateMissionPhase(.listening)
        } else {
            updateMissionPhase(.standby)
        }
    }

    @MainActor deinit {
        amplitudeTimer?.invalidate()
        cleanupRecognitionResources()
        deactivateAudioSession()
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func present(error: Error) {
        if let jarvisError = error as? JarvisError {
            alertMessage = jarvisError.errorDescription ?? jarvisError.localizedDescription
        } else if let urlError = error as? URLError {
            alertMessage = JarvisError.networkFailure(reason: urlError.localizedDescription).localizedDescription
        } else {
            alertMessage = error.localizedDescription
        }
        showAlert = true
        updateMissionPhase(.standby, headlineOverride: "Standby")
    }

    private func configureObservers() {
        $isListening
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateAccessibilityLabel()
                    self?.recalculateMissionPhase()
                }
            }
            .store(in: &cancellables)

        $isSpeaking
            .dropFirst()
            .sink { [weak self] newValue in
                Task { @MainActor in
                    self?.updateAccessibilityLabel()
                    self?.recalculateMissionPhase()
                    if newValue == false, self?.autoResumeListening == true {
                        self?.handleAutoResume()
                    }
                }
            }
            .store(in: &cancellables)

        $isProcessing
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateAccessibilityLabel()
                    self?.recalculateMissionPhase()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] notification in
                guard let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      AVAudioSession.InterruptionType(rawValue: typeValue) == .began else {
                    return
                }
                Task { @MainActor in
                    self?.stopListening(userInitiated: true)
                    self?.stopSpeaking()
                }
            }
            .store(in: &cancellables)

        #if canImport(UIKit)
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.stopListening(userInitiated: true)
                    self?.stopSpeaking()
                }
            }
            .store(in: &cancellables)
        #endif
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

    private static func buildLocaleOptions() -> [LocaleOption] {
        let supported = SFSpeechRecognizer.supportedLocales()
        let formatter = Locale.current
        return supported.map { locale in
            let name = formatter.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
            return LocaleOption(id: locale.identifier, displayName: name.capitalized, locale: locale)
        }
        .sorted { $0.displayName < $1.displayName }
    }

    private static func resolveDefaultLocale(from options: [LocaleOption]) -> LocaleOption {
        if let match = options.first(where: { $0.id == Locale.current.identifier }) {
            return match
        }
        return options.first(where: { $0.id == "en-US" }) ?? options.first ?? LocaleOption(id: "en-US", displayName: "English (United States)", locale: Locale(identifier: "en-US"))
    }
}

@MainActor
private extension JarvisViewModel {
    func handleSpeechSynthesizerDidFinish() {
        amplitudeTimer?.invalidate()
        amplitudeTimer = nil
        speakAmplitude = 0
        isSpeaking = false
        updateMissionPhase(autoResumeListening ? .listening : .standby, headlineOverride: autoResumeListening ? "Awaiting directive" : "Standby")
    }

    func handleSpeechSynthesizerDidCancel() {
        amplitudeTimer?.invalidate()
        amplitudeTimer = nil
        speakAmplitude = 0
        isSpeaking = false
        updateMissionPhase(.standby, headlineOverride: "Standby")
    }
}

extension JarvisViewModel: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handleSpeechSynthesizerDidFinish()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handleSpeechSynthesizerDidCancel()
        }
    }
}

extension JarvisViewModel: SFSpeechRecognizerDelegate {
    nonisolated func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        Task { @MainActor [weak self] in
            self?.speechRecognizerAvailable = available
        }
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
