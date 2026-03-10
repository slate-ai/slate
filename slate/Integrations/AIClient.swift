import Foundation

struct ErrorResponse: Codable {
    let error: String
}

struct RateLimitResponse: Codable {
    let error: String
    let type: String
    let limit: Int
    let remaining: Int
    let resetTime: Int64
    let retryAfter: Int
}

// MARK: - Streaming Events
enum StreamingEvent {
    case text(String)
    case webSearchStarted(query: String)
    case webSearchQueryUpdate(partialQuery: String)
    case webSearchResults([WebSearchResult])
    case citation(ClaudeCitation, blockIndex: Int)
    case blockEnd(index: Int)
}

// MARK: - AI Provider Manager

class AIProviderManager: ObservableObject {
    static let shared = AIProviderManager()

    @Published var selectedProviderType: AIProviderType {
        didSet {
            UserDefaults.standard.set(selectedProviderType.rawValue, forKey: "selectedProviderType")
            // Reset model to provider default if the current model isn't valid for the new provider.
            // For Ollama, validate against dynamically fetched models (if any).
            let validModels = selectedProviderType == .ollama
                ? ollamaModels
                : selectedProviderType.availableModels
            if validModels.isEmpty || !validModels.contains(where: { $0.id == selectedModelID }) {
                selectedModelID = selectedProviderType.defaultModel
            }
        }
    }

    @Published var selectedModelID: String {
        didSet {
            UserDefaults.standard.set(selectedModelID, forKey: "selectedModelID")
        }
    }

    /// Base URL for the local Ollama daemon (not sensitive — stored in UserDefaults).
    @Published var ollamaBaseURL: String {
        didSet {
            UserDefaults.standard.set(ollamaBaseURL, forKey: "ollamaBaseURL")
        }
    }

    /// Models fetched from the running Ollama daemon via /api/tags.
    @Published var ollamaModels: [(id: String, name: String)] = []

    private let anthropicProvider = AnthropicProvider()
    private let openAIProvider    = OpenAIProvider()
    private let geminiProvider    = GeminiProvider()
    private let ollamaProvider    = OllamaProvider()

    private var activeProvider: AIProvider {
        switch selectedProviderType {
        case .anthropic: return anthropicProvider
        case .openai:    return openAIProvider
        case .gemini:    return geminiProvider
        case .ollama:    return ollamaProvider
        }
    }

    private init() {
        let storedProvider = UserDefaults.standard.string(forKey: "selectedProviderType")
        let provider = AIProviderType(rawValue: storedProvider ?? "") ?? .anthropic
        self.selectedProviderType = provider
        self.ollamaBaseURL = UserDefaults.standard.string(forKey: "ollamaBaseURL")
            ?? OllamaProvider.defaultBaseURL

        let storedModel = UserDefaults.standard.string(forKey: "selectedModelID")
        // For Ollama the model list isn't known yet at init — accept any stored value.
        if let model = storedModel,
           provider == .ollama || provider.availableModels.contains(where: { $0.id == model }) {
            self.selectedModelID = model
        } else {
            self.selectedModelID = provider.defaultModel
        }
    }

    /// Queries the local Ollama daemon for installed models and updates `ollamaModels`.
    func fetchOllamaModels() async {
        let models = await ollamaProvider.fetchModels()
        await MainActor.run {
            self.ollamaModels = models
            // Auto-select first model if the current selection isn't in the list
            if selectedProviderType == .ollama,
               !models.isEmpty,
               !models.contains(where: { $0.id == selectedModelID }) {
                selectedModelID = models[0].id
            }
        }
    }

    func streamMessage(messages: [Message], tabType: TabType) async throws -> AsyncThrowingStream<StreamingEvent, Error> {
        return try await activeProvider.streamMessage(
            messages: messages,
            model: selectedModelID,
            tabType: tabType
        )
    }
}
