import Foundation
import SwiftData

/// Manages automatic archiving of old sessions
class AutoArchiveManager {
    private var timer: Timer?
    private let modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    /// Starts the auto-archive timer that checks every hour
    func startAutoArchiving() {
        // Run immediately on start
        performAutoArchive()
        
        // Set up timer to run every hour
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            self.performAutoArchive()
        }
    }
    
    /// Stops the auto-archive timer
    func stopAutoArchiving() {
        timer?.invalidate()
        timer = nil
    }
    
    /// Performs the actual auto-archiving check (public for testing)
    func performAutoArchive() {
        do {
            // Fetch all non-archived sessions
            let descriptor = FetchDescriptor<Session>(
                predicate: #Predicate<Session> { session in
                    session.isArchived == false
                }
            )
            
            let sessions = try modelContext.fetch(descriptor)
            var archivedCount = 0
            
            for session in sessions {
                if session.shouldAutoArchive() && session.hasMeaningfulContent() {
                    session.archive()
                    archivedCount += 1
                }
            }
            
            // Also clean up any existing empty archived sessions
            cleanupEmptyArchivedSessions()
            
            if archivedCount > 0 {
                try modelContext.save()
                print("Auto-archived \(archivedCount) session(s)")
            }
            
        } catch {
            print("Error during auto-archive: \(error)")
        }
    }
    
    /// Removes empty archived sessions that have no meaningful content
    private func cleanupEmptyArchivedSessions() {
        do {
            // Fetch all archived sessions
            let descriptor = FetchDescriptor<Session>(
                predicate: #Predicate<Session> { session in
                    session.isArchived == true
                }
            )
            
            let archivedSessions = try modelContext.fetch(descriptor)
            var deletedCount = 0
            
            for session in archivedSessions {
                if !session.hasMeaningfulContent() {
                    modelContext.delete(session)
                    deletedCount += 1
                }
            }
            
            if deletedCount > 0 {
                try modelContext.save()
                print("Cleaned up \(deletedCount) empty archived session(s)")
            }
            
        } catch {
            print("Error during empty session cleanup: \(error)")
        }
    }
    
    deinit {
        stopAutoArchiving()
    }
}

/// Manages the creation of sessions and tabs with consolidated logic
class SessionManager {
    
    /// Detects if a query should be treated as a URL and processes it accordingly
    /// - Parameter query: The input query string
    /// - Returns: A tuple containing (processedURL, isURL, displayTitle)
    public static func processQueryForURL(_ query: String) -> (url: String?, isURL: Bool, title: String) {
        if query.hasPrefix("http://") || query.hasPrefix("https://") {
            // Already has protocol, use as-is
            return (url: query, isURL: true, title: query)
        } else if isDomainLike(query) {
            // Looks like a domain, add https://
            return (url: "https://" + query, isURL: true, title: query)
        } else {
            // Not a URL
            return (url: nil, isURL: false, title: query)
        }
    }
    
    /// Determines if a string looks like a domain name
    /// - Parameter query: The input string to check
    /// - Returns: True if it looks like a domain, false otherwise
    private static func isDomainLike(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Must contain at least one dot
        guard trimmed.contains(".") else { return false }
        
        // Should not contain spaces (domains don't have spaces)
        guard !trimmed.contains(" ") else { return false }
        
        // Should not end with punctuation that suggests it's a sentence
        let sentenceEndings = [".", "!", "?", ",", ";", ":"]
        for ending in sentenceEndings {
            if trimmed.hasSuffix(ending) && trimmed.count > ending.count {
                // Check if it's just a trailing period that could be part of a domain
                if ending == "." {
                    // Allow single trailing period only if it looks like a domain otherwise
                    let withoutTrailingPeriod = String(trimmed.dropLast())
                    return isDomainLikeWithoutPunctuation(withoutTrailingPeriod)
                } else {
                    return false
                }
            }
        }
        
        return isDomainLikeWithoutPunctuation(trimmed)
    }
    
    /// Helper to check domain-like structure without punctuation concerns
    private static func isDomainLikeWithoutPunctuation(_ query: String) -> Bool {
        // Split by dots
        let parts = query.split(separator: ".")
        
        // Must have at least 2 parts (e.g., "google.com")
        guard parts.count >= 2 else { return false }
        
        // Each part should be reasonable length and contain only valid domain characters
        for part in parts {
            // Empty parts not allowed
            guard !part.isEmpty else { return false }
            
            // Parts should be reasonable length (1-63 characters per DNS spec)
            guard part.count <= 63 else { return false }
            
            // Should contain only letters, numbers, and hyphens (basic domain validation)
            let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
            guard part.rangeOfCharacter(from: allowedCharacters.inverted) == nil else { return false }
            
            // Should not start or end with hyphen
            guard !part.hasPrefix("-") && !part.hasSuffix("-") else { return false }
        }
        
        // Last part (TLD) should be at least 2 characters and all letters
        if let lastPart = parts.last {
            guard lastPart.count >= 2 else { return false }
            guard lastPart.rangeOfCharacter(from: CharacterSet.letters.inverted) == nil else { return false }
        }
        
        // Additional heuristic: if it's a single word with dots, more likely to be a domain
        // vs. a sentence with periods
        let totalLength = query.count
        let dotCount = query.filter { $0 == "." }.count
        
        // If there are too many dots relative to length, might be a sentence
        // This is a heuristic: sentences tend to have periods more frequently
        if dotCount > 3 && totalLength / dotCount < 10 {
            return false
        }
        
        return true
    }
    
    /// Creates a new session with a single tab based on the query and tab type
    /// - Parameters:
    ///   - query: The search query or URL
    ///   - tabType: The type of tab to create
    ///   - sessionName: Optional name for the session (if empty, will use tab title)
    ///   - modelContext: The SwiftData model context
    /// - Returns: The newly created session
    static func createSession(
        query: String,
        tabType: TabType,
        sessionName: String = "",
        modelContext: ModelContext
    ) -> Session {
        
        let tab = createTab(query: query, tabType: tabType, modelContext: modelContext)
        
        // Use session name if provided, otherwise use tab title
        let finalSessionName = sessionName.isEmpty ? tab.title : sessionName
        
        let session = Session(name: finalSessionName, tabs: [tab])
        modelContext.insert(session)
        
        return session
    }
    
    /// Creates a new tab based on the query and tab type
    /// - Parameters:
    ///   - query: The search query or URL
    ///   - tabType: The type of tab to create
    ///   - modelContext: The SwiftData model context
    /// - Returns: The newly created tab
    static func createTab(
        query: String,
        tabType: TabType,
        modelContext: ModelContext
    ) -> Tab {
        
        var finalTabType = tabType
        var urlString: String? = nil
        var finalQuery = query
        var title = query
        
        // First, check if the query should be treated as a URL regardless of tab type
        let urlDetection = processQueryForURL(query)
        
        // Handle different tab types
        switch tabType {
        case .web:
            // For web tabs, ensure URL has proper protocol
            if query.isEmpty {
                // Empty query means blank tab - don't set URL
                urlString = nil
                title = "New Tab"
            } else if urlDetection.isURL {
                // Use detected URL
                urlString = urlDetection.url
                title = urlDetection.title
            } else {
                // Not a URL, add https:// prefix
                urlString = "https://" + query
                title = query
            }
            
        case .auto:
            // For auto tabs, intelligently determine the best action
            if urlDetection.isURL {
                // Treat as web URL
                urlString = urlDetection.url
                finalTabType = .web
                title = urlDetection.title
            } else {
                // Treat as search query
                let searchURL = "https://www.google.com/search?q=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)"
                urlString = searchURL
                finalTabType = .web
                title = "Search: \(query)"
                finalQuery = query
            }
            
        case .search:
            // For search tabs, check if it's a URL first
            if urlDetection.isURL {
                // If it's a URL, treat as web tab
                urlString = urlDetection.url
                finalTabType = .web
                title = urlDetection.title
            } else {
                // Otherwise, create a web search
                let searchURL = "https://www.google.com/search?q=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)"
                urlString = searchURL
                finalTabType = .web
                title = "Search: \(query)"
                finalQuery = query
            }
            
        case .html:
            // For HTML tabs, create placeholder content
            let placeholderHTML = """
            <!DOCTYPE html>
            <html>
            <head>
                <title>HTML Content</title>
                <style>
                    body { font-family: -apple-system, sans-serif; padding: 20px; }
                    h1 { color: #007AFF; }
                </style>
            </head>
            <body>
                <h1>HTML Content</h1>
                <p>This is a placeholder HTML tab. HTML tabs are typically created from existing HTML content.</p>
            </body>
            </html>
            """
            
            // Create a basic tab and then set the HTML content
            let tab = Tab(title: "HTML Content", type: .html)
            tab.htmlContent = placeholderHTML
            modelContext.insert(tab)
            return tab
            
        case .ask:
            // For AI chat tabs, check if it's a URL first
            if urlDetection.isURL {
                // If it's a URL, treat as web tab
                urlString = urlDetection.url
                finalTabType = .web
                title = urlDetection.title
            } else {
                // Otherwise, keep as ask type
                title = query
                finalQuery = query
            }
            
        default:
            // For AI chat tabs, check if it's a URL first
            if urlDetection.isURL {
                // If it's a URL, treat as web tab
                urlString = urlDetection.url
                finalTabType = .web
                title = urlDetection.title
            } else {
                // Otherwise, keep as ask type
                title = query
                finalQuery = query
            }
        }
        
        // Create the tab using the direct constructor to avoid circular dependency
        let tab = Tab(
            url: urlString,
            initialQuery: finalQuery,
            title: title,
            type: finalTabType
        )
        
        // Ensure AI model is inserted for non-web tabs
        if finalTabType != .web, let ai = tab.ai {
            modelContext.insert(ai)
        }
        
        
        return tab
    }
    
    /// Processes a URL bar input and returns the appropriate URL to navigate to
    /// - Parameter input: The user input from the URL bar
    /// - Returns: A URL string to navigate to (either the processed URL or a Google search URL)
    public static func processURLBarInput(_ input: String) -> String {
        let trimmedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInput.isEmpty else { return "" }
        
        let result = processQueryForURL(trimmedInput)
        
        if result.isURL {
            // It's a URL, return the processed URL
            return result.url ?? trimmedInput
        } else {
            // Not a URL, create a Google search URL
            let encodedQuery = trimmedInput.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmedInput
            return "https://www.google.com/search?q=\(encodedQuery)"
        }
    }

}
