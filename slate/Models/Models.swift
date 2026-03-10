import Foundation
import SwiftData

// MARK: - API Models (for external communication)
struct Message: Codable {
    let role: String
    let content: String
}

struct StreamingRequest: Codable {
    let messages: [Message]
    let type: String
    let delayMs: Int?
}

// Legacy response models (keeping for backward compatibility)
struct StreamingResponse: Codable {
    let text: String
}

struct AlternativeStreamingResponse: Codable {
    let content: String?
    let delta: String?
    let message: String?
    
    var text: String {
        return content ?? delta ?? message ?? ""
    }
}

// MARK: - Claude Streaming Response Models
struct ClaudeStreamingChunk: Codable {
    let type: String
    let message: ClaudeMessage?
    let contentBlock: ClaudeContentBlock?
    let delta: ClaudeDelta?
    let usage: ClaudeUsage?
    let index: Int?
    
    enum CodingKeys: String, CodingKey {
        case type
        case message
        case contentBlock = "content_block"
        case delta
        case usage
        case index
    }
}

struct ClaudeMessage: Codable {
    let id: String
    let type: String
    let role: String
    let model: String
    let content: [ClaudeContentBlock]
    let stopReason: String?
    let stopSequence: String?
    let usage: ClaudeUsage?
    
    enum CodingKeys: String, CodingKey {
        case id, type, role, model, content
        case stopReason = "stop_reason"
        case stopSequence = "stop_sequence"
        case usage
    }
}

struct ClaudeContentBlock: Codable {
    let type: String
    let text: String?
    let id: String?
    let name: String?
    let input: [String: AnyCodable]?
    let toolUseId: String?
    let content: [ClaudeContentBlock]?
    let isError: Bool?
    
    // Web search result fields (when type is "web_search_result")
    let title: String?
    let url: String?
    let encryptedContent: String?
    let pageAge: String?
    
    enum CodingKeys: String, CodingKey {
        case type, text, id, name, input, content
        case toolUseId = "tool_use_id"
        case isError = "is_error"
        case title, url
        case encryptedContent = "encrypted_content"
        case pageAge = "page_age"
    }
}

struct ClaudeDelta: Codable {
    let type: String?
    let text: String?
    let partialJson: String?
    let citation: ClaudeCitation?
    let stopReason: String?
    let stopSequence: String?
    
    enum CodingKeys: String, CodingKey {
        case type, text
        case partialJson = "partial_json"
        case citation
        case stopReason = "stop_reason"
        case stopSequence = "stop_sequence"
    }
}

struct ClaudeCitation: Codable {
    let type: String
    let citedText: String?
    let url: String?
    let title: String?
    let encryptedIndex: String?
    let startIndex: Int?
    let endIndex: Int?
    
    enum CodingKeys: String, CodingKey {
        case type
        case citedText = "cited_text"
        case url, title
        case encryptedIndex = "encrypted_index"
        case startIndex = "start_index"
        case endIndex = "end_index"
    }
}

// MARK: - Web Search Tool Models
struct WebSearchResult: Codable, Identifiable {
    let type: String
    let url: String
    let title: String
    let encryptedContent: String?
    let pageAge: String?
    
    var id: String { url }
    
    enum CodingKeys: String, CodingKey {
        case type, url, title
        case encryptedContent = "encrypted_content"
        case pageAge = "page_age"
    }
}

struct WebSearchToolInput: Codable {
    let query: String
    let maxResults: Int?
    
    enum CodingKeys: String, CodingKey {
        case query
        case maxResults = "max_results"
    }
}

struct ClaudeUsage: Codable {
    let inputTokens: Int
    let cacheCreationInputTokens: Int
    let cacheReadInputTokens: Int
    let outputTokens: Int
    let serviceTier: String?
    let serverToolUse: ClaudeServerToolUse?
    
    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
        case outputTokens = "output_tokens"
        case serviceTier = "service_tier"
        case serverToolUse = "server_tool_use"
    }
}

struct ClaudeServerToolUse: Codable {
    let webSearchRequests: Int?
    
    enum CodingKeys: String, CodingKey {
        case webSearchRequests = "web_search_requests"
    }
}

// Helper for decoding Any type
struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if container.decodeNil() {
            self.value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            self.value = bool
        } else if let int = try? container.decode(Int.self) {
            self.value = int
        } else if let double = try? container.decode(Double.self) {
            self.value = double
        } else if let string = try? container.decode(String.self) {
            self.value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            self.value = array.map { $0.value }
        } else if let dictionary = try? container.decode([String: AnyCodable].self) {
            self.value = dictionary.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "AnyCodable cannot decode value")
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch self.value {
        case is NSNull:
            try container.encodeNil()
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dictionary as [String: Any]:
            try container.encode(dictionary.mapValues { AnyCodable($0) })
        default:
            let context = EncodingError.Context(codingPath: container.codingPath, debugDescription: "AnyCodable cannot encode value")
            throw EncodingError.invalidValue(self.value, context)
        }
    }
}

// MARK: - SwiftData Models (for local persistence)
@Model
final class ChatMessage {
    var id: UUID
    var role: MessageRole
    var content: String
    var timestamp: Date
    var ai: AI?
    var metadataJSON: String? // Store web search results, citations, and other metadata as JSON
    
    enum MessageRole: String, Codable {
        case user
        case assistant
    }
    
    init(role: MessageRole, content: String, timestamp: Date, metadataJSON: String? = nil) {
        self.id = UUID()
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.ai = nil
        self.metadataJSON = metadataJSON
    }
    
    // Helper to get web search query from metadata
    var webSearchQuery: String? {
        guard let metadataJSON = metadataJSON,
              let data = metadataJSON.data(using: .utf8),
              let metadata = try? JSONDecoder().decode(MessageMetadata.self, from: data) else {
            return nil
        }
        return metadata.webSearchQuery
    }
    
    // Helper to get web search results from metadata
    var webSearchResults: [WebSearchResult]? {
        guard let metadataJSON = metadataJSON,
              let data = metadataJSON.data(using: .utf8),
              let metadata = try? JSONDecoder().decode(MessageMetadata.self, from: data) else {
            return nil
        }
        return metadata.webSearchResults
    }
    
    // Helper to get citations from metadata
    var citations: [ClaudeCitation]? {
        guard let metadataJSON = metadataJSON,
              let data = metadataJSON.data(using: .utf8),
              let metadata = try? JSONDecoder().decode(MessageMetadata.self, from: data) else {
            return nil
        }
        return metadata.citations
    }
    
    // Helper to set metadata
    func setMetadata(_ metadata: MessageMetadata) {
        if let encoded = try? JSONEncoder().encode(metadata),
           let jsonString = String(data: encoded, encoding: .utf8) {
            self.metadataJSON = jsonString
        }
    }
}

// Metadata structure for storing additional message information
struct MessageMetadata: Codable {
    var webSearchQuery: String?
    var webSearchResults: [WebSearchResult]?
    var citations: [ClaudeCitation]?
}

enum LLMModel: String, CaseIterable, Codable {
    // Anthropic
    case claudeOpus45    = "claude-opus-4-5-20251101"
    case claudeSonnet45  = "claude-sonnet-4-5-20251015"
    case claudeHaiku35   = "claude-haiku-3-5-20251022"
    // OpenAI
    case gpt4o           = "gpt-4o"
    case gpt4oMini       = "gpt-4o-mini"
    case gpt4Turbo       = "gpt-4-turbo"
    // Gemini
    case gemini20Flash   = "gemini-2.0-flash"
    case gemini15Pro     = "gemini-1.5-pro"
    case gemini15Flash   = "gemini-1.5-flash"

    class LLMModelEntry {
        var id: String
        var provider: String
        var hidden: Bool

        init(id: String, provider: String, hidden: Bool) {
            self.id = id
            self.provider = provider
            self.hidden = hidden
        }
    }

    var instance: LLMModelEntry {
        switch self {
        case .claudeOpus45:   return LLMModelEntry(id: rawValue, provider: "anthropic", hidden: false)
        case .claudeSonnet45: return LLMModelEntry(id: rawValue, provider: "anthropic", hidden: false)
        case .claudeHaiku35:  return LLMModelEntry(id: rawValue, provider: "anthropic", hidden: false)
        case .gpt4o:          return LLMModelEntry(id: rawValue, provider: "openai",    hidden: false)
        case .gpt4oMini:      return LLMModelEntry(id: rawValue, provider: "openai",    hidden: false)
        case .gpt4Turbo:      return LLMModelEntry(id: rawValue, provider: "openai",    hidden: false)
        case .gemini20Flash:  return LLMModelEntry(id: rawValue, provider: "gemini",    hidden: false)
        case .gemini15Pro:    return LLMModelEntry(id: rawValue, provider: "gemini",    hidden: false)
        case .gemini15Flash:  return LLMModelEntry(id: rawValue, provider: "gemini",    hidden: false)
        }
    }

    var id: String { rawValue }
}

@Model
final class AI {
    var initialQuery: String
    //var model: LLMModel

    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.ai) var messages: [ChatMessage] = []
    
    init(initialQuery: String){
        self.initialQuery = initialQuery
    }
}

@Model
final class Session {
    var name: String
    var tabs: [Tab]
    var createdAt: Date
    var isArchived: Bool
    var archivedAt: Date?
    var lastAccessedAt: Date
    var isPinned: Bool = false
    var isFavorite: Bool = false  // Default value for backward compatibility
    var lastActiveTabUUID: String? // Track the last active tab UUID for this session

    init(name: String, tabs: [Tab] = [], createdAt: Date = Date(), isArchived: Bool = false, archivedAt: Date? = nil, lastAccessedAt: Date = Date(), isPinned: Bool = false, isFavorite: Bool = false) {
        self.name = name
        self.tabs = tabs
        self.createdAt = createdAt
        self.isArchived = isArchived
        self.archivedAt = archivedAt
        self.lastAccessedAt = lastAccessedAt
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.lastActiveTabUUID = nil
    }
    
    /// Archives the session with current timestamp
    func archive() {
        self.isArchived = true
        self.archivedAt = Date()
    }
    
    /// Restores the session from archive
    func restore() {
        self.isArchived = false
        self.archivedAt = nil
        self.createdAt = Date() // Update to current time to show at top
        self.lastAccessedAt = Date() // Mark as recently accessed
    }
    
    /// Updates the last accessed timestamp to current time
    func updateLastAccessed() {
        self.lastAccessedAt = Date()
    }
    
    /// Checks if session should be auto-archived (older than 24 hours since last access)
    /// Pinned and favorite sessions are never auto-archived
    func shouldAutoArchive() -> Bool {
        let twentyFourHoursAgo = Date().addingTimeInterval(-24 * 60 * 60)
        return lastAccessedAt < twentyFourHoursAgo && !isArchived && !isPinned && !isFavorite
    }
    
    /// Pins the session to prevent auto-archiving
    func pin() {
        self.isPinned = true
    }
    
    /// Unpins the session, allowing auto-archiving
    func unpin() {
        self.isPinned = false
    }
    
    /// Adds the session to favorites
    func favorite() {
        self.isFavorite = true
    }
    
    /// Removes the session from favorites
    func unfavorite() {
        self.isFavorite = false
    }
    
    /// Sets the last accessed time (for testing purposes)
    func setLastAccessed(to date: Date) {
        self.lastAccessedAt = date
    }
    
    /// Updates the last active tab for this session
    func setLastActiveTab(_ tab: Tab) {
        self.lastActiveTabUUID = tab.ensureUUID()
    }
    
    /// Gets the last active tab for this session, falls back to first tab if not found
    func getLastActiveTab() -> Tab? {
        // Try to find the tab with the stored UUID first
        if let tabUUID = lastActiveTabUUID,
           let activeTab = tabs.first(where: { $0.uuid == tabUUID }) {
            return activeTab
        }
        
        // Fall back to first tab if stored tab not found
        return tabs.first
    }
    
    /// Updates the session title based on the first tab if it's a web tab and has a meaningful title
    func updateTitleFromFirstTab() {
        guard let firstTab = tabs.first else { return }
        
        // For web tabs, always update session title with the tab's title unless it's empty
        if firstTab.type == .web && !firstTab.title.isEmpty {
            self.name = firstTab.title
        }
    }
    
    /// Checks if session has meaningful content worth archiving
    /// Returns false for empty sessions or sessions with only blank tabs
    func hasMeaningfulContent() -> Bool {
        // Empty sessions should not be archived
        guard !tabs.isEmpty else { return false }
        
        // Check if session has at least one tab with meaningful content
        return tabs.contains { tab in
            switch tab.type {
            case .web:
                // Web tabs are meaningful if they have a URL (not just blank tabs)
                return tab.url != nil && !tab.url!.isEmpty
            case .ask, .shopping, .science, .image, .html, .news, .travel, .search, .auto:
                // Non-web tabs are meaningful if they have content or queries
                return tab.initialQuery != nil && !tab.initialQuery!.isEmpty
            }
        }
    }
}

class TabEntry {
    var title: String
    var icon: String
    var hidden: Bool
    
    init(title: String, icon: String, hidden: Bool = false) {
        self.title = title
        self.icon = icon
        self.hidden = hidden
    }
}

enum TabType: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case ask = "ask"
    case web = "web"
    case shopping = "shopping"
    case science = "science"
    case image = "image"
    case html = "html"
    case news = "news"
    case travel = "travel"
    case search = "search"

    var displayName: String {
        switch self {
        case .web:
            return "Web"
        case .ask:
            return "Ask"
        case .auto:
            return "Auto"
        case .shopping:
            return "Shopping"
        case .science:
            return "Science"
        case .image:
            return "Image"
        case .search:
            return "Search"
        case .html:
            return "HTML"
        case .news:
            return "News"
        case .travel:
            return "Travel"
        }
    }
    
    var instance: TabEntry {
        switch self {
        case .auto:
            return TabEntry(title: "Auto", icon: "sparkle", hidden: true)
        case .ask:
            return TabEntry(title: "Ask", icon: "sparkle")
        case .web:
            return TabEntry(title: "Web", icon: "globe.europe.africa.fill", hidden: true)
        case .shopping:
            return TabEntry(title: "Shopping", icon: "bag.fill", hidden: true)
        case .science:
            return TabEntry(title: "Science", icon: "atom", hidden: true)
        case .image:
            return TabEntry(title: "Image", icon: "photo", hidden: true)
        case .search:
            return TabEntry(title: "Search", icon: "globe.europe.africa.fill")
        case .html:
            return TabEntry(title: "HTML", icon: "richtext.page.fill", hidden: true)
        case .news:
            return TabEntry(title: "News", icon: "newspaper.fill", hidden: true)
        case .travel:
            return TabEntry(title: "Travel", icon: "paperplane.circle.fill", hidden: true)
        }
    }
    
    var id: String { rawValue }
}

@Model
final class Tab {
    var uuid: String? // Unique identifier for the tab (optional for migration compatibility)
    var url: String?
    var initialQuery: String?
    var title: String
    var timestamp: Date
    var typeRawValue: String = TabType.web.rawValue
    var htmlContent: String? // New property for storing HTML content
    var faviconURL: String? // Property for storing favicon URL
    var sortIndex: Int = 0 // Stable ordering index for tabs
    @Relationship(deleteRule: .cascade) var ai: AI?
    
    var type: TabType {
        get { TabType(rawValue: typeRawValue) ?? .web }
        set { typeRawValue = newValue.rawValue }
    }
    
    init(url: String? = nil, initialQuery : String? = nil, title: String? = nil, timestamp: Date = Date(), type: TabType = .web, htmlContent: String? = nil, faviconURL: String? = nil) {
        self.uuid = UUID().uuidString
        self.url = url
        self.initialQuery = initialQuery
        self.title = (title != nil) ? title! : (initialQuery ?? url ?? "Untitled")
        self.timestamp = timestamp
        self.typeRawValue = type.rawValue
        self.htmlContent = htmlContent
        self.faviconURL = faviconURL
        self.sortIndex = 0
        
        // Create AI model for non-web tabs
        if type != .web, let query = initialQuery {
            self.ai = AI(initialQuery: query)
        }
    }
    
    /// Ensures the tab has a UUID, generating one if missing (for migration compatibility)
    func ensureUUID() -> String {
        if let existingUUID = uuid {
            return existingUUID
        } else {
            let newUUID = UUID().uuidString
            self.uuid = newUUID
            return newUUID
        }
    }
} 


class TabRepresentation: Codable {
    var type: TabType
    var title: String?
    var url: String?
    var initialQuery: String?
    var htmlContent: String?

    init(type: TabType, title: String?, url: String?, initialQuery: String?, htmlContent: String?) {
        self.type = type
        self.title = title
        self.url = url
        self.initialQuery = initialQuery
        self.htmlContent = htmlContent
    }
}

// MARK: - Download Models

enum DownloadStatus: String, CaseIterable, Codable {
    case pending = "pending"
    case downloading = "downloading"
    case completed = "completed"
    case failed = "failed"
    case cancelled = "cancelled"
    case paused = "paused"
}

@Model
final class Download {
    var id: UUID
    var url: String
    var filename: String
    var originalFilename: String
    var localPath: String?
    var statusRawValue: String = DownloadStatus.pending.rawValue
    var progress: Double = 0.0
    var totalBytes: Int64 = 0
    var downloadedBytes: Int64 = 0
    var startedAt: Date
    var completedAt: Date?
    var error: String?
    var mimeType: String?
    var session: Session?
    
    var status: DownloadStatus {
        get { DownloadStatus(rawValue: statusRawValue) ?? .pending }
        set { statusRawValue = newValue.rawValue }
    }
    
    var isCompleted: Bool {
        return status == .completed
    }
    
    var isActive: Bool {
        return status == .downloading || status == .pending
    }
    
    var fileSize: String {
        return ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }
    
    var downloadedSize: String {
        return ByteCountFormatter.string(fromByteCount: downloadedBytes, countStyle: .file)
    }
    
    // Check if the downloaded file still exists on disk
    var fileExistsOnDisk: Bool {
        guard let localPath = localPath else { return false }
        return FileManager.default.fileExists(atPath: localPath)
    }
    
    // Get the actual filename from the local path (includes duplicates like "(1)")
    var actualFilename: String {
        guard let localPath = localPath else { return filename }
        return URL(fileURLWithPath: localPath).lastPathComponent
    }
    
    init(url: String, filename: String, originalFilename: String? = nil, mimeType: String? = nil, session: Session? = nil) {
        self.id = UUID()
        self.url = url
        self.filename = filename
        self.originalFilename = originalFilename ?? filename
        self.mimeType = mimeType
        self.session = session
        self.startedAt = Date()
    }
    
    func updateProgress(downloadedBytes: Int64, totalBytes: Int64) {
        self.downloadedBytes = downloadedBytes
        self.totalBytes = totalBytes
        self.progress = totalBytes > 0 ? Double(downloadedBytes) / Double(totalBytes) : 0.0
    }
    
    func markCompleted(localPath: String) {
        self.status = .completed
        self.localPath = localPath
        self.completedAt = Date()
        self.progress = 1.0
        self.downloadedBytes = self.totalBytes
    }
    
    func markFailed(error: String) {
        self.status = .failed
        self.error = error
    }
    
    func cancel() {
        self.status = .cancelled
    }
    
    func pause() {
        self.status = .paused
    }
    
    func resume() {
        self.status = .downloading
    }
}
