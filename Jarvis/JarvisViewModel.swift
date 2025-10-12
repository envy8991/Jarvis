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

    enum LanguageModelProvider: String, CaseIterable, Identifiable, Hashable {
        case gemini
        case chatGPT

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .gemini: return "Gemini"
            case .chatGPT: return "ChatGPT"
            }
        }

        var readinessLabel: String {
            switch self {
            case .gemini: return "Gemini Link"
            case .chatGPT: return "OpenAI Link"
            }
        }

        var apiKeyDisplayName: String {
            switch self {
            case .gemini: return "Gemini API key"
            case .chatGPT: return "OpenAI API key"
            }
        }

        var integrationDetail: String {
            switch self {
            case .gemini: return "Jarvis will route prompts through Google Gemini for responses."
            case .chatGPT: return "Jarvis will use OpenAI's ChatGPT for conversational intelligence."
            }
        }

        var userDefaultsKey: String {
            switch self {
            case .gemini: return UserDefaultsKeys.geminiAPIKey
            case .chatGPT: return UserDefaultsKeys.chatGPTAPIKey
            }
        }
    }

    struct EnvironmentSnapshot {
        var atmosphericPressure: Double
        var temperature: Double
        var humidity: Double
        var threatLevel: Double

        var displayTitle: String {
            if threatLevel > 7 { return "ELEVATED" }
            if threatLevel > 4 { return "MONITORING" }
            return "STABLE"
        }
    }

    struct TelemetrySnapshot {
        var cpuUsage: Double
        var networkLoad: Double
        var systemIntegrity: Double
        var latency: Double
        var environment: EnvironmentSnapshot

        static func baseline() -> TelemetrySnapshot {
            TelemetrySnapshot(
                cpuUsage: 18,
                networkLoad: 12,
                systemIntegrity: 98,
                latency: 0.32,
                environment: EnvironmentSnapshot(atmosphericPressure: 101.3, temperature: 22.4, humidity: 42, threatLevel: 2.0)
            )
        }
    }

    struct ProactiveIntel: Identifiable {
        enum Category {
            case mission
            case system
            case threat

            var systemImage: String {
                switch self {
                case .mission: return "target"
                case .system: return "cpu"
                case .threat: return "shield.lefthalf.filled"
                }
            }

            var accent: Color {
                switch self {
                case .mission: return Color.cyan
                case .system: return Color.green
                case .threat: return Color.red
                }
            }
        }

        let id = UUID()
        let title: String
        let detail: String
        let category: Category
    }

    struct ReadinessStatus: Identifiable {
        enum Level {
            case ready
            case pending
            case blocked
            case info

            var accentColor: Color {
                switch self {
                case .ready: return Color.green
                case .pending: return Color.yellow
                case .blocked: return Color.red
                case .info: return Color.cyan.opacity(0.7)
                }
            }

            var statusLabel: String {
                switch self {
                case .ready: return "Ready"
                case .pending: return "Pending"
                case .blocked: return "Action Needed"
                case .info: return "Configured"
                }
            }
        }

        let id = UUID()
        let label: String
        let detail: String
        let level: Level

        var accentColor: Color { level.accentColor }
        var statusLabel: String { level.statusLabel }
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
    @Published private(set) var telemetry: TelemetrySnapshot
    @Published private(set) var proactiveIntel: ProactiveIntel?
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
    @Published private(set) var readinessStatuses: [ReadinessStatus]
    @Published private(set) var selectedModelProvider: LanguageModelProvider
    @Published private(set) var speechAuthorizationReadiness: ReadinessStatus = ReadinessStatus(
        label: "Speech Interface",
        detail: "Assessing speech authorization.",
        level: .pending
    )
    @Published private(set) var microphonePermissionReadiness: ReadinessStatus = ReadinessStatus(
        label: "Microphone",
        detail: "Awaiting microphone status.",
        level: .pending
    )
    @Published private(set) var recognizerReadiness: ReadinessStatus = ReadinessStatus(
        label: "Voice Channel",
        detail: "Calibrating systems.",
        level: .pending
    )

    private var speechRecognizer: SFSpeechRecognizer?
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechSynthesizer = AVSpeechSynthesizer()
    private let geminiService: GeminiService
    private let chatGPTService: ChatGPTService
    private let geminiAPIKeyProvider: () -> String?
    private let chatGPTAPIKeyProvider: () -> String?

    private var cancellables = Set<AnyCancellable>()
    private var amplitudeTimer: Timer?

    private let conversationStore = ConversationStore()
    private let systemPrompt = "You are J.A.R.V.I.S., a precise and proactive AI assistant. Respond succinctly, offer next steps unprompted, and maintain a professional yet warm tone."
    private let maxContextLimit = 12
    private var availableLocales: [LocaleOption]

    private var transcriptBuffer = ""
    private var telemetryCancellable: AnyCancellable?
    private var speechAuthorizationState: SFSpeechRecognizerAuthorizationStatus
    private var microphonePermissionState: AVAudioSession.RecordPermission
    private var lastConnectivityIssue: String?
    private var lastErrorWasPermissionDenial = false
    private var hasPresentedPermissionAlert = false

    override init() {
        let defaults = UserDefaults.standard
        let storedRate = defaults.object(forKey: UserDefaultsKeys.voiceRate) as? Double ?? 0.48
        let storedPitch = defaults.object(forKey: UserDefaultsKeys.voicePitch) as? Double ?? 1.05
        let storedAutoResume = defaults.object(forKey: UserDefaultsKeys.autoResume) as? Bool ?? true
        let storedPlayChime = defaults.object(forKey: UserDefaultsKeys.playChime) as? Bool ?? true
        let storedVerbose = defaults.object(forKey: UserDefaultsKeys.verbose) as? Bool ?? true
        let storedLimit = defaults.object(forKey: UserDefaultsKeys.conversationLimit) as? Int ?? 6

        missionPhase = .standby
        telemetry = .baseline()
        proactiveIntel = nil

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
        speechRecognizer = SFSpeechRecognizer(locale: resolvedLocale.locale)

        conversationEntries = conversationStore.load()
        readinessStatuses = []
        speechAuthorizationState = SFSpeechRecognizer.authorizationStatus()
        microphonePermissionState = AVAudioSession.sharedInstance().recordPermission
        lastConnectivityIssue = nil

        let storedProviderRaw = defaults.string(forKey: UserDefaultsKeys.modelProvider)
        let resolvedProvider = LanguageModelProvider(rawValue: storedProviderRaw ?? "") ?? .gemini
        selectedModelProvider = resolvedProvider

        JarvisViewModel.migrateLegacyAPIKeyIfNeeded(for: resolvedProvider)

        let geminiProviderClosure = JarvisViewModel.makeAPIKeyProvider(for: .gemini)
        let chatGPTProviderClosure = JarvisViewModel.makeAPIKeyProvider(for: .chatGPT)
        geminiAPIKeyProvider = geminiProviderClosure
        chatGPTAPIKeyProvider = chatGPTProviderClosure
        geminiService = GeminiService(apiKeyProvider: geminiProviderClosure)
        chatGPTService = ChatGPTService(apiKeyProvider: chatGPTProviderClosure)

        super.init()

        speechRecognizer?.delegate = self

        if trimConversationIfNeeded() {
            conversationStore.save(conversationEntries)
        }
        if let lastUser = conversationEntries.last(where: { $0.role == .user }) {
            lastUserPrompt = lastUser.text
        }
        if let lastAssistant = conversationEntries.last(where: { $0.role == .assistant }) {
            lastAssistantResponse = lastAssistant.text
        }

        speechSynthesizer.delegate = self
        updateAccessibilityLabel()
        configureObservers()
        startAmbientTelemetry()
        updateMissionPhase(.standby, headlineOverride: verboseStatus ? "Systems online" : nil)
        refreshReadinessSnapshot()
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

    var availableSpeechLocales: [LocaleOption] {
        availableLocales
    }

    func apiKey(for provider: LanguageModelProvider) -> String {
        storedAPIKey(for: provider) ?? ""
    }

    @discardableResult
    func updateAPIKey(_ newValue: String, for provider: LanguageModelProvider) -> String {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaults = UserDefaults.standard

        if trimmed.isEmpty {
            defaults.removeObject(forKey: provider.userDefaultsKey)
        } else {
            defaults.set(trimmed, forKey: provider.userDefaultsKey)
        }

        if provider == selectedModelProvider {
            notifyApiKeyUpdate()
        }

        return trimmed
    }

    private func storedAPIKey(for provider: LanguageModelProvider) -> String? {
        switch provider {
        case .gemini:
            return geminiAPIKeyProvider()
        case .chatGPT:
            return chatGPTAPIKeyProvider()
        }
    }

    private static func makeAPIKeyProvider(for provider: LanguageModelProvider) -> () -> String? {
        {
            Self.storedAPIKeyValue(for: provider)
        }
    }

    private static func storedAPIKeyValue(for provider: LanguageModelProvider) -> String? {
        let defaults = UserDefaults.standard
        guard let raw = defaults.string(forKey: provider.userDefaultsKey)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    private static func migrateLegacyAPIKeyIfNeeded(for provider: LanguageModelProvider) {
        let defaults = UserDefaults.standard
        guard let legacy = defaults.string(forKey: UserDefaultsKeys.apiKey)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !legacy.isEmpty else {
            return
        }

        let existing = defaults.string(forKey: provider.userDefaultsKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if existing == nil || existing?.isEmpty == true {
            defaults.set(legacy, forKey: provider.userDefaultsKey)
        }
    }

    private func refreshReadinessSnapshot() {
        rebuildSpeechAuthorizationReadiness()
        rebuildMicrophonePermissionReadiness()
        rebuildRecognizerReadiness()

        readinessStatuses = [
            recognizerReadiness,
            speechAuthorizationReadiness,
            microphonePermissionReadiness,
            networkReadinessStatus(),
            autoResumeStatus(),
            verboseStatusRow()
        ]
    }

    private func rebuildSpeechAuthorizationReadiness() {
        let level: ReadinessStatus.Level
        let detail: String

        switch speechAuthorizationState {
        case .authorized:
            if speechRecognizer == nil {
                level = .blocked
                detail = "Speech recognition unavailable for \(selectedSpeechLocale.displayName)."
            } else if speechRecognizer?.isAvailable == false {
                level = .pending
                detail = "Speech recognition temporarily unavailable. Monitoring for readiness."
            } else {
                level = .ready
                detail = "Calibrated for \(selectedSpeechLocale.displayName)."
            }
        case .notDetermined:
            level = .pending
            detail = "Awaiting permission to access speech recognition."
        case .denied:
            level = .blocked
            detail = "Enable speech recognition access in Settings."
        case .restricted:
            level = .blocked
            detail = "Speech recognition is restricted on this device."
        @unknown default:
            level = .pending
            detail = "Speech recognition status unknown."
        }

        speechAuthorizationReadiness = ReadinessStatus(label: "Speech Interface", detail: detail, level: level)
    }

    private func rebuildMicrophonePermissionReadiness() {
        let level: ReadinessStatus.Level
        let detail: String

        switch microphonePermissionState {
        case .granted:
            level = .ready
            detail = "Microphone capture granted."
        case .denied:
            level = .blocked
            detail = "Allow microphone access so Jarvis can hear you."
        case .undetermined:
            level = .pending
            detail = "Awaiting microphone permission."
        @unknown default:
            level = .pending
            detail = "Microphone permission status unknown."
        }

        microphonePermissionReadiness = ReadinessStatus(label: "Microphone", detail: detail, level: level)
    }

    private func rebuildRecognizerReadiness() {
        guard let recognizer = speechRecognizer else {
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Speech recognition unavailable for \(selectedSpeechLocale.displayName).",
                level: .blocked
            )
            return
        }

        switch speechAuthorizationState {
        case .authorized:
            break
        case .notDetermined:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Awaiting speech authorization to initialize channel.",
                level: .pending
            )
            return
        case .denied:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Grant speech recognition access to engage the channel.",
                level: .blocked
            )
            return
        case .restricted:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Speech recognition is restricted on this device.",
                level: .blocked
            )
            return
        @unknown default:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Speech authorization status unknown.",
                level: .pending
            )
            return
        }

        switch microphonePermissionState {
        case .granted:
            break
        case .denied:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Allow microphone access to open the channel.",
                level: .blocked
            )
            return
        case .undetermined:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Awaiting microphone permission to open the channel.",
                level: .pending
            )
            return
        @unknown default:
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Microphone permission status unknown.",
                level: .pending
            )
            return
        }

        if recognizer.isAvailable == false {
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Speech recognition temporarily offline. Monitoring link.",
                level: .pending
            )
            return
        }

        if isListening {
            recognizerReadiness = ReadinessStatus(
                label: "Voice Channel",
                detail: "Channel open. Listening for directives.",
                level: .ready
            )
            return
        }

        recognizerReadiness = ReadinessStatus(
            label: "Voice Channel",
            detail: "Ready for activation at \(selectedSpeechLocale.displayName).",
            level: .ready
        )
    }

    private func networkReadinessStatus() -> ReadinessStatus {
        let provider = selectedModelProvider
        guard storedAPIKey(for: provider) != nil else {
            return ReadinessStatus(label: provider.readinessLabel, detail: "Add your \(provider.apiKeyDisplayName) to enable responses.", level: .pending)
        }

        if let issue = lastConnectivityIssue {
            return ReadinessStatus(label: provider.readinessLabel, detail: issue, level: .pending)
        }

        return ReadinessStatus(label: provider.readinessLabel, detail: "\(provider.displayName) credentials loaded. Ready for deployment.", level: .ready)
    }

    private func autoResumeStatus() -> ReadinessStatus {
        let detail: String
        if autoResumeListening {
            detail = "Enabled. Jarvis will resume listening after speaking."
        } else {
            detail = "Disabled. Jarvis awaits manual activation after responses."
        }
        return ReadinessStatus(label: "Auto Resume Listening", detail: detail, level: .info)
    }

    private func verboseStatusRow() -> ReadinessStatus {
        let detail = verboseStatus ? "Verbose status updates are on." : "Verbose status updates are off."
        return ReadinessStatus(label: "Verbose Updates", detail: detail, level: .info)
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
        lastConnectivityIssue = nil
        refreshReadinessSnapshot()
        guard verboseStatus else { return }
        statusHeadline = "\(selectedModelProvider.displayName) credentials updated"
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.statusHeadline = nil
        }
    }

    func updateModelProvider(to newProvider: LanguageModelProvider) {
        guard newProvider != selectedModelProvider else { return }
        selectedModelProvider = newProvider
        UserDefaults.standard.set(newProvider.rawValue, forKey: UserDefaultsKeys.modelProvider)
        lastConnectivityIssue = nil
        refreshReadinessSnapshot()
        guard verboseStatus else { return }
        statusHeadline = "Switched to \(newProvider.displayName)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.statusHeadline = nil
        }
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
        refreshReadinessSnapshot()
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
        refreshReadinessSnapshot()
    }

    func updateConversationLimit(_ newValue: Int) {
        let clamped = max(2, min(newValue, maxContextLimit))
        contextLimit = clamped
        UserDefaults.standard.set(clamped, forKey: UserDefaultsKeys.conversationLimit)
        if trimConversationIfNeeded() {
            conversationStore.save(conversationEntries)
        }
    }

    func updateSpeechLocale(to option: LocaleOption) {
        guard option != selectedSpeechLocale else { return }
        if isListening {
            stopListening(userInitiated: true)
        }
        selectedSpeechLocale = option
        UserDefaults.standard.set(option.id, forKey: UserDefaultsKeys.localeIdentifier)
        speechRecognizer = SFSpeechRecognizer(locale: option.locale)
        if let recognizer = speechRecognizer {
            recognizer.delegate = self
        } else {
            present(error: JarvisError.speechUnavailable)
        }
        refreshReadinessSnapshot()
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
            lastErrorWasPermissionDenial = false
            hasPresentedPermissionAlert = false
            updateMissionPhase(.listening, headlineOverride: "Listening")
            refreshReadinessSnapshot()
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

        speechAuthorizationState = speechStatus
        refreshReadinessSnapshot()

        guard speechStatus == .authorized else {
            throw JarvisError.speechUnauthorized(status: speechStatus)
        }

        let microphoneGranted = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }

        microphonePermissionState = microphoneGranted ? .granted : .denied
        refreshReadinessSnapshot()

        guard microphoneGranted else {
            throw JarvisError.microphoneDenied
        }

        lastErrorWasPermissionDenial = false
        hasPresentedPermissionAlert = false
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
                let transcript = result.bestTranscription.formattedString
                self.transcriptBuffer = transcript
                self.lastUserPrompt = transcript

                if result.isFinal {
                    self.stopListening(userInitiated: false)
                    self.handlePrompt(transcript, source: .voice)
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
        refreshReadinessSnapshot()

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
        let provider = selectedModelProvider
        registerUserMessage(trimmed)

        isProcessing = true
        let statusText = source == .manual ? "Processing manual directive" : "Consulting the Stark archives"
        updateMissionPhase(.analyzing, headlineOverride: statusText)

        Task {
            let start = Date()
            do {
                let reply: String
                switch provider {
                case .gemini:
                    reply = try await geminiService.generateResponse(for: trimmed, history: history, systemPrompt: systemPrompt)
                case .chatGPT:
                    reply = try await chatGPTService.generateResponse(for: trimmed, history: history, systemPrompt: systemPrompt)
                }
                await MainActor.run {
                    self.registerAssistantMessage(reply)
                    self.isProcessing = false
                    self.lastResponseLatency = Date().timeIntervalSince(start)
                    self.lastConnectivityIssue = nil
                    self.refreshReadinessSnapshot()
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

    private func conversationContext() -> [LanguageModelMessage] {
        let relevantEntries = conversationEntries.suffix(contextLimit * 2)
        return relevantEntries.map { entry in
            switch entry.role {
            case .assistant:
                return LanguageModelMessage(role: .assistant, text: entry.text)
            case .user:
                return LanguageModelMessage(role: .user, text: entry.text)
            case .system:
                return LanguageModelMessage(role: .system, text: entry.text)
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

    @discardableResult
    private func trimConversationIfNeeded() -> Bool {
        let maxEntries = contextLimit * 2
        guard conversationEntries.count > maxEntries else { return false }
        conversationEntries = Array(conversationEntries.suffix(maxEntries))
        return true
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

    private func startAmbientTelemetry() {
        telemetryCancellable?.cancel()
        telemetryCancellable = Timer.publish(every: 2.4, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    self.refreshTelemetry()
                    self.updateProactiveIntel()
                }
            }
    }

    private func refreshTelemetry() {
        let amplitudeBoost = Double(max(speakAmplitude, micAmplitude)) * 24

        let cpuTarget: Double
        let networkTarget: Double
        switch missionPhase {
        case .standby:
            cpuTarget = 20
            networkTarget = 14
        case .listening:
            cpuTarget = 36
            networkTarget = 24
        case .analyzing:
            cpuTarget = 66
            networkTarget = 52
        case .responding:
            cpuTarget = 48
            networkTarget = 32
        }

        let updatedCpu = clamp((telemetry.cpuUsage * 0.6) + (cpuTarget + Double.random(in: -6...6) + amplitudeBoost) * 0.4, min: 8, max: 98)
        let updatedNetwork = clamp((telemetry.networkLoad * 0.6) + (networkTarget + Double.random(in: -8...8)) * 0.4, min: 4, max: 100)
        let integrityDrift = clamp(telemetry.systemIntegrity - Double.random(in: 0...0.6) + (missionPhase == .standby ? 0.3 : -0.4), min: 72, max: 100)
        let latencyBase = lastResponseLatency ?? telemetry.latency
        let updatedLatency = clamp((telemetry.latency * 0.5) + (latencyBase * 0.5) + Double.random(in: -0.05...0.05), min: 0.08, max: 0.85)

        var environment = telemetry.environment
        environment.temperature = clamp(environment.temperature + Double.random(in: -0.4...0.6) + (missionPhase == .responding ? 0.2 : 0), min: 18, max: 32)
        environment.humidity = clamp(environment.humidity + Double.random(in: -1.5...1.5), min: 25, max: 70)
        environment.atmosphericPressure = clamp(environment.atmosphericPressure + Double.random(in: -0.6...0.6), min: 98, max: 105)
        if missionPhase == .analyzing {
            environment.threatLevel = clamp(environment.threatLevel + Double.random(in: -0.3...0.7), min: 0, max: 10)
        } else {
            environment.threatLevel = clamp(environment.threatLevel + Double.random(in: -0.4...0.3) - 0.1, min: 0, max: 10)
        }

        telemetry = TelemetrySnapshot(
            cpuUsage: updatedCpu,
            networkLoad: updatedNetwork,
            systemIntegrity: integrityDrift,
            latency: updatedLatency,
            environment: environment
        )
    }

    private func updateProactiveIntel() {
        let chance = Double.random(in: 0...1)
        guard chance > 0.25 else {
            proactiveIntel = nil
            return
        }

        switch missionPhase {
        case .standby:
            proactiveIntel = ProactiveIntel(
                title: "System Sweep",
                detail: "All sub-systems nominal. Ready to route power to new directives.",
                category: .system
            )
        case .listening:
            proactiveIntel = ProactiveIntel(
                title: "Listening Channel",
                detail: "Input gain calibrated to \(selectedSpeechLocale.displayName). Background noise filters at 92% efficiency.",
                category: .mission
            )
        case .analyzing:
            proactiveIntel = ProactiveIntel(
                title: "Data Forge",
                detail: "Cross-referencing Stark archives with \(contextLimit) turn memory for optimal response synthesis.",
                category: .mission
            )
        case .responding:
            proactiveIntel = ProactiveIntel(
                title: "Response Channel",
                detail: "Modulating speech with rate \(voiceRate.formatted(.number.precision(.fractionLength(2)))) and pitch \(voicePitch.formatted(.number.precision(.fractionLength(2)))).",
                category: .system
            )
        }
    }

    private func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.min(Swift.max(value, lower), upper)
    }

    @MainActor deinit {
        amplitudeTimer?.invalidate()
        cleanupRecognitionResources()
        deactivateAudioSession()
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        telemetryCancellable?.cancel()
    }

    private func present(error: Error) {
        var permissionDenied = false
        if let jarvisError = error as? JarvisError {
            switch jarvisError {
            case .networkFailure(let reason):
                lastConnectivityIssue = "Connection issue: \(reason)"
            case .requestTimeout:
                lastConnectivityIssue = "\(selectedModelProvider.displayName) request timed out."
            case .serviceRateLimited:
                lastConnectivityIssue = "\(selectedModelProvider.displayName) temporarily rate limited responses."
            case .speechUnauthorized(let status):
                permissionDenied = status == .denied || status == .restricted || status == .notDetermined
            case .microphoneDenied:
                permissionDenied = true
            default:
                break
            }
            alertMessage = jarvisError.errorDescription ?? jarvisError.localizedDescription
        } else if let urlError = error as? URLError {
            alertMessage = JarvisError.networkFailure(reason: urlError.localizedDescription).localizedDescription
            lastConnectivityIssue = "Connection issue: \(urlError.localizedDescription)"
        } else {
            alertMessage = error.localizedDescription
        }
        lastErrorWasPermissionDenial = permissionDenied
        if permissionDenied {
            if !hasPresentedPermissionAlert {
                showAlert = true
                hasPresentedPermissionAlert = true
            }
        } else {
            showAlert = true
            hasPresentedPermissionAlert = false
        }
        updateMissionPhase(.standby, headlineOverride: "Standby")
        refreshReadinessSnapshot()
        handleAutoResume()
    }

    private func configureObservers() {
        $isListening
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateAccessibilityLabel()
                    self?.recalculateMissionPhase()
                    self?.refreshReadinessSnapshot()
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
            .removeDuplicates()
            .sink { [weak self] newValue in
                Task { @MainActor in
                    guard let self else { return }
                    self.updateAccessibilityLabel()
                    self.recalculateMissionPhase()
                    if newValue == false,
                       self.autoResumeListening,
                       self.isSpeaking == false,
                       self.isListening == false {
                        self.handleAutoResume()
                    }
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
        guard autoResumeListening, !isProcessing, !isListening, !isSpeaking else { return }
        if lastErrorWasPermissionDenial,
           (speechAuthorizationState != .authorized || microphonePermissionState != .granted) {
            return
        }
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

extension JarvisViewModel: SFSpeechRecognizerDelegate {
    nonisolated func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.refreshReadinessSnapshot()
            let statusMessage = available ? "Speech recognition online" : "Speech recognition temporarily offline"
            self.updateStatusHeadline(with: statusMessage)
        }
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
