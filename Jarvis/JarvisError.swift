import Foundation
import Speech

enum JarvisError: LocalizedError {
    case speechUnavailable
    case speechUnauthorized(status: SFSpeechRecognizerAuthorizationStatus)
    case microphoneDenied
    case missingAPIKey
    case emptyResponse
    case networkFailure(reason: String)
    case decodingFailure
    case requestTimeout
    case serviceRateLimited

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
        case .networkFailure(let reason):
            return "Jarvis couldn't reach the Gemini service: \(reason)."
        case .decodingFailure:
            return "Jarvis received an unexpected response format from Gemini."
        case .requestTimeout:
            return "Gemini took too long to respond. Please try again."
        case .serviceRateLimited:
            return "Gemini is temporarily rate limiting requests. Give it a moment and try again."
        }
    }
}
