import Foundation

class OpenAIProvider: AIProvider {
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
        guard let apiKey = AIKeyManager.shared.getAPIKey(for: .openai) else {
            throw AIError.missingAPIKey(.openai)
        }

        guard let url = URL(string: "https://api.openai.com/v1/responses") else {
            throw AIError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model":        model,
            "instructions": tabType.systemPrompt,
            "input":        messages.map { ["role": $0.role, "content": $0.content] },
            "stream":       true,
            "tools":        [["type": "web_search_preview"]],
            "include":      ["web_search_call.results", "web_search_call.action.sources"]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let (bytes, response) = try await self.session.bytes(for: request)

                    if let http = response as? HTTPURLResponse {
                        print("[OpenAI] HTTP status: \(http.statusCode)")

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
                            let body = String(data: data, encoding: .utf8) ?? "Unknown error"
                            print("[OpenAI] Error body: \(body)")
                            continuation.finish(throwing: AIError.serverError("HTTP \(http.statusCode): \(body)"))
                            return
                        }
                    }

                    var collectedResults: [WebSearchResult] = []
                    var hasEmittedResults = false
                    var webSearchWasStarted = false
                    var lastSearchQuery = ""

                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst(6))

                        guard let jsonData  = payload.data(using: .utf8),
                              let json      = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                              let eventType = json["type"] as? String else { continue }

                        switch eventType {

                        // MARK: Web search lifecycle
                        case "response.output_item.added":
                            if let item = json["item"] as? [String: Any],
                               (item["type"] as? String) == "web_search_call" {
                                webSearchWasStarted = true
                                continuation.yield(.webSearchStarted(query: lastSearchQuery))
                            }

                        case "response.web_search_call.in_progress",
                             "response.web_search_call.searching":
                            webSearchWasStarted = true
                            continuation.yield(.webSearchStarted(query: lastSearchQuery))

                        case "response.web_search_call.completed":
                            webSearchWasStarted = true

                        case "response.output_item.done":
                            if let item = json["item"] as? [String: Any] {
                                let itemType = item["type"] as? String ?? "unknown"

                                if itemType == "web_search_call" {
                                    webSearchWasStarted = true
                                    // Extract sources from the completed web_search_call
                                    Self.extractSourcesFromWebSearchCall(item, into: &collectedResults)

                                    // Extract search query from action
                                    if let action = item["action"] as? [String: Any] {
                                        if let queries = action["queries"] as? [String],
                                           let first = queries.first {
                                            lastSearchQuery = first
                                            continuation.yield(.webSearchStarted(query: first))
                                        }
                                    }
                                }

                                // Message item — check for annotations
                                if itemType == "message",
                                   let content = item["content"] as? [[String: Any]] {
                                    for part in content {
                                        if (part["type"] as? String) == "output_text",
                                           let annotations = part["annotations"] as? [[String: Any]] {
                                            for annotation in annotations {
                                                Self.collectAnnotation(annotation,
                                                                       into: &collectedResults,
                                                                       continuation: continuation)
                                            }
                                        }
                                    }
                                    if !hasEmittedResults && !collectedResults.isEmpty {
                                        hasEmittedResults = true
                                        continuation.yield(.webSearchResults(collectedResults))
                                    }
                                }
                            }

                        // MARK: Streaming text
                        case "response.output_text.delta":
                            if let delta = json["delta"] as? String {
                                continuation.yield(.text(delta))
                            }

                        // MARK: Content part done
                        case "response.content_part.done":
                            if let part = json["part"] as? [String: Any],
                               (part["type"] as? String) == "output_text",
                               let annotations = part["annotations"] as? [[String: Any]], !annotations.isEmpty {
                                for annotation in annotations {
                                    Self.collectAnnotation(annotation,
                                                           into: &collectedResults,
                                                           continuation: continuation)
                                }
                                if !hasEmittedResults && !collectedResults.isEmpty {
                                    hasEmittedResults = true
                                    continuation.yield(.webSearchResults(collectedResults))
                                }
                            }

                        // MARK: End of text output
                        case "response.output_text.done":
                            if let annotations = json["annotations"] as? [[String: Any]], !annotations.isEmpty {
                                for annotation in annotations {
                                    Self.collectAnnotation(annotation,
                                                           into: &collectedResults,
                                                           continuation: continuation)
                                }
                            }
                            if !hasEmittedResults && !collectedResults.isEmpty {
                                hasEmittedResults = true
                                continuation.yield(.webSearchResults(collectedResults))
                            }

                        // MARK: Full response completed — final safety-net
                        case "response.completed":
                            if let resp = json["response"] as? [String: Any],
                               let output = resp["output"] as? [[String: Any]] {
                                for item in output {
                                    let itemType = item["type"] as? String ?? ""

                                    // Extract from web_search_call items with sources
                                    if itemType == "web_search_call" {
                                        Self.extractSourcesFromWebSearchCall(item, into: &collectedResults)
                                    }

                                    // Extract from message annotations
                                    if itemType == "message",
                                       let content = item["content"] as? [[String: Any]] {
                                        for part in content {
                                            if (part["type"] as? String) == "output_text",
                                               let annotations = part["annotations"] as? [[String: Any]] {
                                                for annotation in annotations {
                                                    Self.collectAnnotation(annotation,
                                                                           into: &collectedResults,
                                                                           continuation: continuation)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            if !hasEmittedResults && !collectedResults.isEmpty {
                                hasEmittedResults = true
                                continuation.yield(.webSearchResults(collectedResults))
                            }

                        case "error":
                            let errObj = json["error"] as? [String: Any]
                            let message = (errObj?["message"] as? String)
                                ?? (json["message"] as? String)
                                ?? "Unknown API error"
                            continuation.finish(throwing: AIError.serverError(message))
                            return

                        default:
                            break
                        }
                    }

                    // Emit once text starts if we have search results from web_search_call items
                    if webSearchWasStarted && !hasEmittedResults {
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

    /// Extracts source URLs from a completed `web_search_call` output item.
    /// Sources may be in `action.sources`, `results`, or `action.open_url`.
    private static func extractSourcesFromWebSearchCall(
        _ item: [String: Any],
        into results: inout [WebSearchResult]
    ) {
        // action.sources — list of source URLs the model consulted
        if let action = item["action"] as? [String: Any] {
            if let sources = action["sources"] as? [[String: Any]] {
                for source in sources {
                    let url   = source["url"]   as? String ?? source["uri"] as? String ?? ""
                    let title = source["title"] as? String ?? url
                    guard !url.isEmpty, !results.contains(where: { $0.url == url }) else { continue }
                    results.append(WebSearchResult(
                        type: "web_search_result", url: url, title: title,
                        encryptedContent: source["snippet"] as? String, pageAge: nil))
                }
            }

            // open_page action — single URL the model opened
            if let openURL = action["url"] as? String, !openURL.isEmpty,
               !results.contains(where: { $0.url == openURL }) {
                let title = action["title"] as? String ?? openURL
                results.append(WebSearchResult(
                    type: "web_search_result", url: openURL, title: title,
                    encryptedContent: nil, pageAge: nil))
            }
        }

        // Top-level results array (when include=web_search_call.results)
        if let itemResults = item["results"] as? [[String: Any]] {
            for r in itemResults {
                let url   = r["url"]   as? String ?? ""
                let title = r["title"] as? String ?? url
                guard !url.isEmpty, !results.contains(where: { $0.url == url }) else { continue }
                results.append(WebSearchResult(
                    type: "web_search_result", url: url, title: title,
                    encryptedContent: r["snippet"] as? String, pageAge: nil))
            }
        }
    }

    /// Parses a single url_citation annotation and emits a `.citation` event.
    private static func collectAnnotation(
        _ annotation: [String: Any],
        into results: inout [WebSearchResult],
        continuation: AsyncThrowingStream<StreamingEvent, Error>.Continuation
    ) {
        guard (annotation["type"] as? String) == "url_citation",
              let url   = annotation["url"]   as? String,
              let title = annotation["title"] as? String else { return }

        if !results.contains(where: { $0.url == url }) {
            results.append(WebSearchResult(
                type: "web_search_result", url: url, title: title,
                encryptedContent: nil, pageAge: nil))
        }

        let citation = ClaudeCitation(
            type: "url_citation", citedText: nil, url: url, title: title,
            encryptedIndex: nil,
            startIndex: annotation["start_index"] as? Int,
            endIndex: annotation["end_index"] as? Int)
        continuation.yield(.citation(citation, blockIndex: 0))
    }

    private static func fallbackRateLimit() -> RateLimitResponse {
        RateLimitResponse(
            error: "Rate limit exceeded", type: "rate_limit_exceeded",
            limit: 0, remaining: 0,
            resetTime: Int64(Date().timeIntervalSince1970 * 1000) + 60_000,
            retryAfter: 60)
    }
}
