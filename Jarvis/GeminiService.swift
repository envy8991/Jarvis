import Foundation

struct GeminiService {
    var apiKeyProvider: () -> String?

    func generateResponse(
        for prompt: String,
        history: [JarvisMessage],
        persona: String?
    ) async throws -> String {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw JarvisError.emptyResponse
        }

        guard let apiKey = apiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !apiKey.isEmpty else {
            throw JarvisError.missingAPIKey
        }

        var components = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent")
        components?.queryItems = [URLQueryItem(name: "key", value: apiKey)]

        guard let url = components?.url else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase

        let payload = GeminiRequest(
            systemInstruction: persona.flatMap { instruction in
                let trimmedInstruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmedInstruction.isEmpty ? nil : GeminiSystemInstruction(parts: [GeminiPart(text: trimmedInstruction)])
            },
            contents: buildContents(history: history, prompt: trimmed)
        )

        request.httpBody = try encoder.encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        switch httpResponse.statusCode {
        case 200..<300:
            break
        case 401:
            throw JarvisError.missingAPIKey
        case 429:
            throw JarvisError.rateLimited
        case 500..<600:
            throw JarvisError.serviceUnavailable
        default:
            throw JarvisError.serviceError(code: httpResponse.statusCode)
        }

        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)

        guard let text = decoded.candidates?
            .compactMap({ candidate in
                candidate.content?.parts?
                    .compactMap { $0.text?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .joined(separator: "\n")
            })
            .first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw JarvisError.emptyResponse
        }

        return text
    }

    private func buildContents(history: [JarvisMessage], prompt: String) -> [GeminiContent] {
        var contents = history.compactMap { message -> GeminiContent? in
            switch message.role {
            case .user:
                return GeminiContent(role: "user", parts: [GeminiPart(text: message.text)])
            case .assistant:
                return GeminiContent(role: "model", parts: [GeminiPart(text: message.text)])
            case .system:
                return nil
            }
        }

        contents.append(GeminiContent(role: "user", parts: [GeminiPart(text: prompt)]))
        return contents
    }
}

private struct GeminiRequest: Encodable {
    let systemInstruction: GeminiSystemInstruction?
    let contents: [GeminiContent]
}

private struct GeminiSystemInstruction: Encodable {
    let role: String
    let parts: [GeminiPart]

    init(role: String = "system", parts: [GeminiPart]) {
        self.role = role
        self.parts = parts
    }
}

private struct GeminiContent: Codable {
    let role: String
    let parts: [GeminiPart]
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
