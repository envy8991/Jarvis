import Foundation
import Speech

enum JarvisError: LocalizedError {
    case speechUnavailable
    case speechUnauthorized(status: SFSpeechRecognizerAuthorizationStatus)
    case microphoneDenied
    case missingAPIKey
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .speechUnavailable:
            return "Speech recognition is not available on this device."
        case .speechUnauthorized(let status):
            switch status {
            case .denied:
                return "Speech recognition access has been denied."
            case .restricted:
                return "Speech recognition is restricted on this device."
            case .notDetermined:
                return "Speech recognition permission has not been granted."
            default:
                return "Speech recognition is unavailable."
            }
        case .microphoneDenied:
            return "Microphone access is required for Jarvis to hear you."
        case .missingAPIKey:
            return "Add your Gemini API key in Settings to enable Jarvis's intelligence."
        case .emptyResponse:
            return "Jarvis was unable to find a suitable answer."
        }
    }
}
