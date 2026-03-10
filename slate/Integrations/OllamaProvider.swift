import Foundation

class OllamaProvider: AIProvider {
    static let defaultBaseURL = "http://localhost:11434"

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest  = 120
        config.timeoutIntervalForResource = 600
        config.waitsForConnectivity       = false  // local daemon — fail fast
        self.session = URLSession(configuration: config)
    }

    private var baseURL: String {
        (UserDefaults.standard.string(forKey: "ollamaBaseURL") ?? Self.defaultBaseURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func streamMessage(messages: [Message], model: String, tabType: TabType)
        async throws -> AsyncThrowingStream<StreamingEvent, Error>
    {
        guard let url = URL(string: "\(baseURL)/api/chat") else {
            throw AIError.serverError("Invalid Ollama URL. Check the base URL in Settings → AI.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Prepend system prompt as the first message
        var apiMessages: [[String: Any]] = [
            ["role": "system", "content": tabType.systemPrompt]
        ]
        apiMessages.append(contentsOf: messages.map { ["role": $0.role, "content": $0.content] })

        let body: [String: Any] = [
            "model":    model,
            "messages": apiMessages,
            "stream":   true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let (bytes, response) = try await self.session.bytes(for: request)

                    if let http = response as? HTTPURLResponse {
                        if http.statusCode == 429 {
                            var data = Data()
                            for try await byte in bytes { data.append(byte) }
                            if let rl = try? JSONDecoder().decode(RateLimitResponse.self, from: data) {
                                continuation.finish(throwing: AIError.rateLimitExceeded(rl))
                            } else {
                                let fallback = RateLimitResponse(
                                    error: "Rate limit exceeded", type: "rate_limit_exceeded",
                                    limit: 0, remaining: 0,
                                    resetTime: Int64(Date().timeIntervalSince1970 * 1000) + 60_000,
                                    retryAfter: 60)
                                continuation.finish(throwing: AIError.rateLimitExceeded(fallback))
                            }
                            return
                        }

                        if http.statusCode != 200 {
                            continuation.finish(throwing: AIError.serverError(
                                "Ollama returned HTTP \(http.statusCode). Is Ollama running at \(self.baseURL)?"))
                            return
                        }
                    }

                    // Ollama streams NDJSON — one JSON object per line
                    for try await line in bytes.lines {
                        guard !line.isEmpty else { continue }
                        if let jsonData = line.data(using: .utf8),
                           let json     = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                           let message  = json["message"] as? [String: Any],
                           let content  = message["content"] as? String,
                           !content.isEmpty {
                            continuation.yield(.text(content))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: AIError.networkError(error))
                }
            }
        }
    }

    // MARK: - Model discovery

    func fetchModels() async -> [(id: String, name: String)] {
        guard let url = URL(string: "\(baseURL)/api/tags") else { return [] }
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = json["models"] as? [[String: Any]] else {
            return []
        }
        return models.compactMap { entry -> (id: String, name: String)? in
            guard let name = entry["name"] as? String else { return nil }
            return (id: name, name: name)
        }
    }
}
