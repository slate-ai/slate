import Foundation

// MARK: - Provider Type

enum AIProviderType: String, CaseIterable, Codable {
    case anthropic = "Anthropic"
    case openai    = "OpenAI"
    case gemini    = "Gemini"
    case ollama    = "Ollama"

    var availableModels: [(id: String, name: String)] {
        switch self {
        case .anthropic:
            return [
                (id: "claude-opus-4-6", name: "Claude Opus 4.6"),
                (id: "claude-sonnet-4-6",    name: "Claude Sonnet 4.6"),
                (id: "claude-haiku-4-5-20251001",     name: "Claude Haiku 4.5")
            ]
        case .openai:
            return [
                (id: "gpt-5.4",     name: "GPT-5.4"),
                (id: "gpt-5.4-pro", name: "GPT-5.4 Pro"),
                (id: "gpt-5",       name: "GPT-5"),
                (id: "gpt-5-mini",  name: "GPT-5 Mini"),
                (id: "gpt-5-nano",  name: "GPT-5 Nano")
            ]
        case .gemini:
            return [
                (id: "gemini-3.1-pro",   name: "Gemini 3.1 Pro"),
                (id: "gemini-3-flash",   name: "Gemini 3 Flash")
            ]
        case .ollama:
            return [] // Dynamic — fetched from the local Ollama daemon at runtime
        }
    }

    var defaultModel: String {
        switch self {
        case .ollama: return "llama3.2"
        default:      return availableModels[0].id
        }
    }

    /// Whether this provider requires an API key (vs. a local base URL)
    var requiresAPIKey: Bool {
        return self != .ollama
    }
}

// MARK: - Provider Protocol

protocol AIProvider {
    func streamMessage(messages: [Message], model: String, tabType: TabType)
        async throws -> AsyncThrowingStream<StreamingEvent, Error>
}

// MARK: - Error

enum AIError: Error, LocalizedError {
    case missingAPIKey(AIProviderType)
    case networkError(Error)
    case serverError(String)
    case rateLimitExceeded(RateLimitResponse)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let provider):
            if provider == .ollama {
                return "Could not connect to Ollama. Make sure Ollama is running and the base URL in Settings → AI is correct."
            }
            return "Missing API key for \(provider.rawValue). Please add your API key in Settings → AI."
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .serverError(let message):
            return "Server error: \(message)"
        case .rateLimitExceeded(let info):
            let minutes = info.retryAfter / 60
            let seconds = info.retryAfter % 60
            if minutes > 0 {
                return "Rate limit exceeded. Please wait \(minutes)m \(seconds)s before trying again."
            } else {
                return "Rate limit exceeded. Please wait \(seconds) seconds before trying again."
            }
        case .invalidResponse:
            return "Invalid response from server"
        }
    }
}
