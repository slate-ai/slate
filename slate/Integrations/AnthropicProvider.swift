import Foundation

class AnthropicProvider: AIProvider {
    private let session: URLSession

    // Matches backend MAX_RETRIES = 3 with exponential backoff
    private let maxRetries = 3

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
        guard let apiKey = AIKeyManager.shared.getAPIKey(for: .anthropic) else {
            throw AIError.missingAPIKey(.anthropic)
        }

        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw AIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey,             forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01",       forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model":      model,
            "max_tokens": 10000,
            "system":     tabType.systemPrompt,
            "stream":     true,
            "tools":      [["type": "web_search_20260209", "name": "web_search"]],
            "messages":   messages.map { ["role": $0.role, "content": $0.content] }
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let maxRetries = self.maxRetries
        return AsyncThrowingStream { continuation in
            Task {
                for attempt in 0...maxRetries {
                    do {
                        let (bytes, response) = try await self.session.bytes(for: request)

                        if let http = response as? HTTPURLResponse {
                            // Overloaded — retry with exponential backoff (matches backend logic)
                            if (http.statusCode == 529 || http.statusCode == 503) && attempt < maxRetries {
                                let delayNs = UInt64(1_000_000_000) * UInt64(pow(2.0, Double(attempt)))
                                print("Anthropic overloaded (HTTP \(http.statusCode)), retrying in \(pow(2.0, Double(attempt)))s… (attempt \(attempt + 1)/\(maxRetries))")
                                try? await Task.sleep(nanoseconds: delayNs)
                                continue
                            }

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
                                continuation.finish(throwing: AIError.serverError("HTTP \(http.statusCode)"))
                                return
                            }
                        }

                        for try await line in bytes.lines {
                            guard line.hasPrefix("data: ") else { continue }
                            let data = String(line.dropFirst(6))
                            if data == "[DONE]" { break }
                            if let jsonData = data.data(using: .utf8),
                               let chunk = try? JSONDecoder().decode(ClaudeStreamingChunk.self, from: jsonData) {
                                for event in Self.extractEvents(from: chunk) {
                                    continuation.yield(event)
                                }
                            }
                        }

                        continuation.finish()
                        return // success

                    } catch {
                        if attempt < maxRetries {
                            let delayNs = UInt64(1_000_000_000) * UInt64(pow(2.0, Double(attempt)))
                            print("Anthropic stream error, retrying… \(error.localizedDescription)")
                            try? await Task.sleep(nanoseconds: delayNs)
                            continue
                        }
                        continuation.finish(throwing: AIError.networkError(error))
                        return
                    }
                }

                continuation.finish(throwing: AIError.serverError("Service temporarily unavailable. Please try again."))
            }
        }
    }

    // MARK: - Chunk parsing (Anthropic-specific)

    private static func extractEvents(from chunk: ClaudeStreamingChunk) -> [StreamingEvent] {
        var events: [StreamingEvent] = []

        switch chunk.type {
        case "content_block_delta":
            if let delta = chunk.delta {
                if delta.type == "text_delta", let text = delta.text {
                    events.append(.text(text))
                }
                if delta.type == "input_json_delta", let partial = delta.partialJson {
                    events.append(.webSearchQueryUpdate(partialQuery: partial))
                }
                if let citation = delta.citation, let idx = chunk.index {
                    events.append(.citation(citation, blockIndex: idx))
                }
            }

        case "content_block_start":
            if let block = chunk.contentBlock {
                if block.type == "text", let text = block.text {
                    events.append(.text(text))
                }
                if block.type == "server_tool_use", let name = block.name, name == "web_search" {
                    let query = block.input?["query"]?.value as? String ?? ""
                    events.append(.webSearchStarted(query: query))
                }
                if block.type == "web_search_tool_result", let content = block.content {
                    let results = parseSearchResults(from: content)
                    if !results.isEmpty { events.append(.webSearchResults(results)) }
                }
            }

        case "content_block_stop":
            if let idx = chunk.index { events.append(.blockEnd(index: idx)) }

        case "message_stop":
            break

        default:
            if let delta = chunk.delta, delta.type == "text_delta", let text = delta.text {
                events.append(.text(text))
            }
        }

        return events
    }

    private static func parseSearchResults(from blocks: [ClaudeContentBlock]) -> [WebSearchResult] {
        var results: [WebSearchResult] = []
        for block in blocks {
            if block.type == "web_search_result", let title = block.title, let url = block.url {
                results.append(WebSearchResult(
                    type: block.type, url: url, title: title,
                    encryptedContent: block.encryptedContent, pageAge: block.pageAge))
            }
            if let nested = block.content {
                results.append(contentsOf: parseSearchResults(from: nested))
            }
        }
        return results
    }

    private static func fallbackRateLimit() -> RateLimitResponse {
        RateLimitResponse(
            error: "Rate limit exceeded", type: "rate_limit_exceeded",
            limit: 0, remaining: 0,
            resetTime: Int64(Date().timeIntervalSince1970 * 1000) + 60_000,
            retryAfter: 60)
    }
}
