import Foundation

class GeminiProvider: AIProvider {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        config.waitsForConnectivity = true
        config.httpMaximumConnectionsPerHost = 5
        self.session = URLSession(configuration: config)
    }

    func streamMessage(messages: [Message], model: String, tabType: TabType)
        async throws -> AsyncThrowingStream<StreamingEvent, Error>
    {
        guard let apiKey = AIKeyManager.shared.getAPIKey(for: .gemini) else {
            throw AIError.missingAPIKey(.gemini)
        }

        let urlString = "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?key=\(apiKey)&alt=sse"
        guard let url = URL(string: urlString) else {
            throw AIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Gemini uses "model" instead of "assistant" for the role
        let contents = messages.map { msg -> [String: Any] in
            let role = msg.role == "assistant" ? "model" : msg.role
            return ["role": role, "parts": [["text": msg.content]]]
        }

        let body: [String: Any] = [
            "system_instruction": [
                "parts": [["text": tabType.systemPrompt]]
            ],
            "contents": contents,
            // Google Search grounding — works on Gemini 2.0+ models
            "tools": [["google_search": [String: Any]()]]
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
                                continuation.finish(throwing: AIError.rateLimitExceeded(Self.fallbackRateLimit()))
                            }
                            return
                        }

                        if http.statusCode != 200 {
                            var data = Data()
                            for try await byte in bytes { data.append(byte) }
                            let errorMsg = String(data: data, encoding: .utf8) ?? "Unknown error"
                            continuation.finish(throwing: AIError.serverError("HTTP \(http.statusCode): \(errorMsg)"))
                            return
                        }
                    }

                    var collectedResults: [WebSearchResult] = []
                    var hasEmittedSearch  = false
                    var hasEmittedResults = false

                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst(6))
                        if payload == "[DONE]" { break }

                        guard let jsonData  = payload.data(using: .utf8),
                              let json      = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                              let candidates = json["candidates"] as? [[String: Any]],
                              let candidate  = candidates.first else { continue }

                        // MARK: Stream text parts
                        if let content = candidate["content"] as? [String: Any],
                           let parts   = content["parts"] as? [[String: Any]] {
                            for part in parts {
                                if let text = part["text"] as? String, !text.isEmpty {
                                    continuation.yield(.text(text))
                                }
                            }
                        }

                        // MARK: Grounding metadata (usually arrives in the final chunk)
                        if let meta = candidate["groundingMetadata"] as? [String: Any] {

                            // Signal that a web search was performed
                            if !hasEmittedSearch,
                               let queries = meta["webSearchQueries"] as? [String],
                               let firstQuery = queries.first {
                                hasEmittedSearch = true
                                continuation.yield(.webSearchStarted(query: firstQuery))
                            }

                            // Collect grounding chunks → WebSearchResult
                            if let chunks = meta["groundingChunks"] as? [[String: Any]] {
                                for chunk in chunks {
                                    guard let web   = chunk["web"] as? [String: Any],
                                          let uri   = web["uri"]   as? String,
                                          let title = web["title"] as? String else { continue }
                                    if !collectedResults.contains(where: { $0.url == uri }) {
                                        collectedResults.append(WebSearchResult(
                                            type: "web_search_result",
                                            url: uri,
                                            title: title,
                                            encryptedContent: nil,
                                            pageAge: nil
                                        ))
                                    }
                                }
                            }

                            // Emit citation events from grounding supports
                            if let supports = meta["groundingSupports"] as? [[String: Any]] {
                                for support in supports {
                                    guard let segment      = support["segment"] as? [String: Any],
                                          let chunkIndices = support["groundingChunkIndices"] as? [Int],
                                          let startIdx     = segment["startIndex"] as? Int,
                                          let endIdx       = segment["endIndex"]   as? Int else { continue }

                                    for idx in chunkIndices where idx < collectedResults.count {
                                        let result   = collectedResults[idx]
                                        let citation = ClaudeCitation(
                                            type: "url_citation",
                                            citedText: segment["text"] as? String,
                                            url: result.url,
                                            title: result.title,
                                            encryptedIndex: nil,
                                            startIndex: startIdx,
                                            endIndex: endIdx
                                        )
                                        continuation.yield(.citation(citation, blockIndex: idx))
                                    }
                                }
                            }
                        }

                        // Emit results panel when the model finishes
                        if let finishReason = candidate["finishReason"] as? String,
                           finishReason == "STOP",
                           !hasEmittedResults, !collectedResults.isEmpty {
                            hasEmittedResults = true
                            continuation.yield(.webSearchResults(collectedResults))
                        }
                    }

                    // Safety net in case finishReason was missing
                    if !hasEmittedResults, !collectedResults.isEmpty {
                        continuation.yield(.webSearchResults(collectedResults))
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: AIError.networkError(error))
                }
            }
        }
    }

    // MARK: - Helpers

    private static func fallbackRateLimit() -> RateLimitResponse {
        RateLimitResponse(
            error: "Rate limit exceeded", type: "rate_limit_exceeded",
            limit: 0, remaining: 0,
            resetTime: Int64(Date().timeIntervalSince1970 * 1000) + 60_000,
            retryAfter: 60)
    }
}
