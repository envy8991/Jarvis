import AVFoundation
import AudioToolbox
import Combine
import CoreGraphics
import Foundation
import Speech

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

    private var transcriptBuffer = ""

    override init() {
        let defaults = UserDefaults.standard
        let storedRate = defaults.object(forKey: UserDefaultsKeys.voiceRate) as? Double ?? 0.48
        let storedPitch = defaults.object(forKey: UserDefaultsKeys.voicePitch) as? Double ?? 1.05
        let storedAutoResume = defaults.object(forKey: UserDefaultsKeys.autoResume) as? Bool ?? true
        let storedPlayChime = defaults.object(forKey: UserDefaultsKeys.playChime) as? Bool ?? true
        let storedVerbose = defaults.object(forKey: UserDefaultsKeys.verbose) as? Bool ?? true

        voiceRate = storedRate
        voicePitch = storedPitch
        autoResumeListening = storedAutoResume
        playLaunchChime = storedPlayChime
        verboseStatus = storedVerbose

        geminiService = GeminiService(apiKeyProvider: { UserDefaults.standard.string(forKey: UserDefaultsKeys.apiKey) })

        super.init()
        speechSynthesizer.delegate = self
        updateAccessibilityLabel()
        configureObservers()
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.statusHeadline = nil
        }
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

    func clearConversation() {
        lastUserPrompt = nil
        lastAssistantResponse = nil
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

    private func processTranscript(_ transcript: String) {
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            updateStatusHeadline(with: "Awaiting directive")
            return
        }

        isProcessing = true
        updateStatusHeadline(with: "Consulting the Stark archives")

        Task {
            do {
                let reply = try await geminiService.generateResponse(for: trimmed)
                await MainActor.run {
                    self.lastAssistantResponse = reply
                    self.isProcessing = false
                    self.updateStatusHeadline(with: "Response ready")
                    self.speak(text: reply)
                }
            } catch {
                await MainActor.run {
                    self.isProcessing = false
                    self.present(error: error)
                }
            }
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

    private func startSpeakingAmplitudeUpdates() {
        amplitudeTimer?.invalidate()
        amplitudeTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.speakAmplitude = CGFloat.random(in: 0.35...1.0)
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
        alertMessage = error.localizedDescription
        showAlert = true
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
