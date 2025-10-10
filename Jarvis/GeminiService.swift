import Foundation

struct GeminiService {
    var apiKeyProvider: () -> String?

    func generateResponse(for prompt: String) async throws -> String {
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

        let payload = GeminiRequest(contents: [GeminiContent(parts: [GeminiPart(text: trimmed)])])
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, 200..<300 ~= httpResponse.statusCode else {
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 401 {
                throw JarvisError.missingAPIKey
            }
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)

        guard let text = decoded.candidates?.compactMap({ $0.content?.parts?.compactMap { $0.text }.joined(separator: "\n") }).first(where: { !$0.isEmpty }) else {
            throw JarvisError.emptyResponse
        }

        return text
    }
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
