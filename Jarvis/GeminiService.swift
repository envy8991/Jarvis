import Foundation

struct LanguageModelMessage: Sendable {
    enum Role: Sendable {
        case user
        case assistant
        case system
    }

    let role: Role
    let text: String
}

struct GeminiService: Sendable {

    var apiKeyProvider: @Sendable () -> String?
    var urlSession: URLSession = .shared
    private let requestTimeout: TimeInterval = 30
    private let retryDelays: [UInt64] = [0, 400_000_000, 800_000_000]

    func generateResponse(for prompt: String, history: [LanguageModelMessage], systemPrompt: String?) async throws -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw JarvisError.emptyResponse
        }

        guard let apiKey = apiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !apiKey.isEmpty else {
            throw JarvisError.missingAPIKey
        }

        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=\(apiKey)") else {
            throw URLError(.badURL)
        }

        let payload = try buildPayload(prompt: trimmed, history: history, systemPrompt: systemPrompt)
        var lastError: Error?

        for (attempt, delay) in retryDelays.enumerated() {
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = requestTimeout
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = payload

            do {
                let (data, response) = try await urlSession.data(for: request)
                return try parseResponse(data: data, response: response)
            } catch {
                lastError = mapError(error)
                if attempt == retryDelays.count - 1 {
                    throw lastError ?? error
                }
            }
        }

        throw lastError ?? JarvisError.networkFailure(reason: "Unknown error")
    }

    private func buildPayload(prompt: String, history: [LanguageModelMessage], systemPrompt: String?) throws -> Data {
        var contents: [GeminiContent] = history.map { message in
            let role: String
            switch message.role {
            case .user: role = "user"
            case .assistant: role = "model"
            case .system: role = "user"
            }
            return GeminiContent(role: role, parts: [GeminiPart(text: message.text)])
        }

        if let systemPrompt, !systemPrompt.isEmpty {
            let instructionPart = GeminiPart(text: "Instruction: \(systemPrompt)")
            contents.insert(GeminiContent(role: "user", parts: [instructionPart]), at: 0)
        }

        contents.append(GeminiContent(role: "user", parts: [GeminiPart(text: prompt)]))

        let payload = GeminiRequest(contents: contents)
        return try JSONEncoder().encode(payload)
    }

    private func parseResponse(data: Data, response: URLResponse) throws -> String {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw JarvisError.networkFailure(reason: "Invalid response")
        }

        switch httpResponse.statusCode {
        case 200..<300:
            break
        case 401:
            throw JarvisError.missingAPIKey
        case 408:
            throw JarvisError.requestTimeout
        case 429:
            throw JarvisError.serviceRateLimited
        default:
            throw JarvisError.networkFailure(reason: HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode))
        }

        do {
            let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
            if let text = decoded.candidates?
                .compactMap({ $0.content?.parts?.compactMap { $0.text }.joined(separator: "\n") })
                .first(where: { !$0.isEmpty }) {
                return text
            } else {
                throw JarvisError.emptyResponse
            }
        } catch is DecodingError {
            throw JarvisError.decodingFailure
        } catch {
            throw error
        }
    }

    private func mapError(_ error: Error) -> Error {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return JarvisError.requestTimeout
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost:
                return JarvisError.networkFailure(reason: "Check your connection.")
            default:
                return urlError
            }
        }
        return error
    }
}

struct ChatGPTService: Sendable {
    var apiKeyProvider: @Sendable () -> String?
    var urlSession: URLSession = .shared
    private let requestTimeout: TimeInterval = 30
    private let retryDelays: [UInt64] = [0, 400_000_000, 800_000_000]
    private let model = "gpt-3.5-turbo"

    func generateResponse(for prompt: String, history: [LanguageModelMessage], systemPrompt: String?) async throws -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw JarvisError.emptyResponse
        }

        guard let apiKey = apiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !apiKey.isEmpty else {
            throw JarvisError.missingAPIKey
        }

        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw URLError(.badURL)
        }

        let payload = try buildPayload(prompt: trimmed, history: history, systemPrompt: systemPrompt)
        var lastError: Error?

        for (attempt, delay) in retryDelays.enumerated() {
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = requestTimeout
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.httpBody = payload

            do {
                let (data, response) = try await urlSession.data(for: request)
                return try parseResponse(data: data, response: response)
            } catch {
                lastError = mapError(error)
                if attempt == retryDelays.count - 1 {
                    throw lastError ?? error
                }
            }
        }

        throw lastError ?? JarvisError.networkFailure(reason: "Unknown error")
    }

    private func buildPayload(prompt: String, history: [LanguageModelMessage], systemPrompt: String?) throws -> Data {
        var messages: [ChatGPTRequest.Message] = []

        if let systemPrompt, !systemPrompt.isEmpty {
            messages.append(ChatGPTRequest.Message(role: "system", content: systemPrompt))
        }

        history.forEach { message in
            let role: String
            switch message.role {
            case .user: role = "user"
            case .assistant: role = "assistant"
            case .system: role = "system"
            }
            messages.append(ChatGPTRequest.Message(role: role, content: message.text))
        }

        messages.append(ChatGPTRequest.Message(role: "user", content: prompt))

        let request = ChatGPTRequest(model: model, messages: messages)
        return try JSONEncoder().encode(request)
    }

    private func parseResponse(data: Data, response: URLResponse) throws -> String {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw JarvisError.networkFailure(reason: "Invalid response")
        }

        switch httpResponse.statusCode {
        case 200..<300:
            break
        case 401:
            throw JarvisError.missingAPIKey
        case 408:
            throw JarvisError.requestTimeout
        case 429:
            throw JarvisError.serviceRateLimited
        default:
            if let message = try? JSONDecoder().decode(ChatGPTErrorResponse.self, from: data).error?.message, !message.isEmpty {
                throw JarvisError.networkFailure(reason: message)
            }
            throw JarvisError.networkFailure(reason: HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode))
        }

        do {
            let decoded = try JSONDecoder().decode(ChatGPTResponse.self, from: data)
            if let text = decoded.choices?.first?.message.content?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return text
            }
            throw JarvisError.emptyResponse
        } catch is DecodingError {
            throw JarvisError.decodingFailure
        } catch {
            throw error
        }
    }

    private func mapError(_ error: Error) -> Error {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return JarvisError.requestTimeout
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost:
                return JarvisError.networkFailure(reason: "Check your connection.")
            default:
                return urlError
            }
        }
        return error
    }
}

private struct ChatGPTRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let messages: [Message]
    let temperature: Double = 0.8
}

private struct ChatGPTResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let role: String?
            let content: String?
        }

        let message: Message
    }

    let choices: [Choice]?
}

private struct ChatGPTErrorResponse: Decodable {
    struct APIError: Decodable {
        let message: String?
    }

    let error: APIError?
}

private struct GeminiRequest: Encodable {
    let contents: [GeminiContent]
}

private struct GeminiContent: Codable {
    let role: String?
    let parts: [GeminiPart]

    init(role: String? = "user", parts: [GeminiPart]) {
        self.role = role
        self.parts = parts
    }
}

private struct GeminiPart: Codable {
    let text: String
}

private struct GeminiResponse: Decodable {
    struct Candidate: Decodable {
        let content: GeminiContentResponse?
    }

    struct GeminiContentResponse: Decodable {
        let parts: [GeminiPartResponse]?
    }

    struct GeminiPartResponse: Decodable {
        let text: String?
    }

    let candidates: [Candidate]?
}
