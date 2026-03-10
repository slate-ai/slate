//
//  MessageView.swift
//  slate
//
//  Created by Kuldeep Kapade on 7/11/25.
//

import SwiftUI
import MarkdownUI
import DotLottie
import SwiftData

struct MessageView: View {
    let message: ChatMessage
    let session: Session
    let currentTab: Tab? // Current tab for positioning new tabs
    let onBranchOut: ((ChatMessage) -> Void)?
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    let onTabCreated: ((Tab) -> Void)? // Callback for when a new tab is created
    let isStreaming: Bool
    let tabType: TabType?
    let streamingWebSearchResults: [WebSearchResult]?
    let streamingWebSearchQuery: String?
    let isWebSearchLoading: Bool
    let streamingCitations: [ClaudeCitation]?
    let streamingContent: String? // Content passed directly during streaming to avoid SwiftData observation
    @Environment(\.modelContext) private var modelContext
    
    init(message: ChatMessage, session: Session, currentTab: Tab? = nil, onBranchOut: ((ChatMessage) -> Void)? = nil, onInAppLinkTapped: ((URL) -> Void)? = nil, onTabCreated: ((Tab) -> Void)? = nil, isStreaming: Bool = false, tabType: TabType? = nil, streamingWebSearchResults: [WebSearchResult]? = nil, streamingWebSearchQuery: String? = nil, isWebSearchLoading: Bool = false, streamingCitations: [ClaudeCitation]? = nil, streamingContent: String? = nil) {
        self.message = message
        self.session = session
        self.currentTab = currentTab
        self.onBranchOut = onBranchOut
        self.onInAppLinkTapped = onInAppLinkTapped
        self.onTabCreated = onTabCreated
        self.isStreaming = isStreaming
        self.tabType = tabType
        self.streamingWebSearchResults = streamingWebSearchResults
        self.streamingWebSearchQuery = streamingWebSearchQuery
        self.isWebSearchLoading = isWebSearchLoading
        self.streamingCitations = streamingCitations
        self.streamingContent = streamingContent
    }
    
    private var userMessageView: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .center){
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(Color.blue.opacity(0.6))
            }
                .frame(width: 42, height: 42, alignment: .center)
            Text(message.content)
                .font(.system(size: 16, weight: .regular))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.blue.opacity(0.1))
                .foregroundColor(.primary)
                .cornerRadius(16)
        }
    }
    
    // MARK: - Helper Functions
    private func copyMarkdownToClipboard() {
        let markdownContent = extractMarkdownContent(from: message.content)
        
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdownContent, forType: .string)
        #elseif os(iOS)
        UIPasteboard.general.string = markdownContent
        #endif
    }
    
    private func extractMarkdownContent(from content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        var markdownLines: [String] = []
        var inHTMLBlock = false
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            // Check for HTML code block start
            if trimmedLine.hasPrefix("```html") {
                inHTMLBlock = true
                continue
            }
            
            // Check for HTML code block end
            if trimmedLine == "```" && inHTMLBlock {
                inHTMLBlock = false
                continue
            }
            
            // Only include lines that are not part of HTML blocks
            if !inHTMLBlock {
                markdownLines.append(line)
            }
        }
        
        return markdownLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    var body: some View {
        HStack {
            if message.role == .user {
                Spacer()
            }
            
            VStack(alignment: .leading, spacing: 4) {
                if message.role == .assistant {
                    VStack(alignment: .leading, spacing: 8) {
                        // Use the new mixed content view for assistant messages
                        // For streaming messages, use streaming content directly to avoid SwiftData observation
                        let displayContent = streamingContent ?? message.content
                        
                        MixedContentView(
                            session: session, 
                            content: displayContent, 
                            isStreaming: isStreaming, 
                            currentTab: currentTab, 
                            onInAppLinkTapped: onInAppLinkTapped, 
                            onTabCreated: onTabCreated,
                            webSearchResults: isStreaming ? streamingWebSearchResults : message.webSearchResults,
                            webSearchQuery: isStreaming ? streamingWebSearchQuery : nil,
                            isWebSearchLoading: isStreaming && (streamingWebSearchQuery != nil),
                            // Show citations during streaming as they arrive
                            citations: isStreaming ? streamingCitations : message.citations
                        )
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color("Foreground"))
                            .foregroundColor(.primary)
                            .cornerRadius(16)
                            .shadow(color: Color.black.opacity(0.07), radius: 1, x: 0, y: 2)
                        
                        // Action buttons for assistant messages - only show when not streaming and message has content
                        if session != nil && !isStreaming && !message.content.isEmpty {
                            HStack(spacing: 8) {
                                // Copy button to copy markdown content to clipboard
                                Button(action: {
                                    copyMarkdownToClipboard()
                                }) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "list.clipboard")
                                            .font(.body)
                                        Text("Copy")
                                            .font(.body)
                                    }
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.1))
                                    .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                                
                                // Branch out button for assistant messages
                                if onBranchOut != nil {
                                    Button(action: {
                                        onBranchOut?(message)
                                    }) {
                                        HStack(spacing: 4) {
                                            Image(systemName: "arrow.triangle.branch")
                                                .font(.body)
                                            Text("Branch in New Tab")
                                                .font(.body)
                                        }
                                        .foregroundColor(.blue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.blue.opacity(0.1))
                                        .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.leading, 16)
                        }
                    }
                } else {
                    userMessageView
                }
            }
            
            if message.role == .assistant {
                Spacer()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 16)
        .shadow(color: Color.black.opacity(0.1), radius: 1, x: 0, y: 1)
    }
}

// MARK: - Mixed Content View
struct MixedContentView: View {
    let content: String
    let isStreaming: Bool
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    let onTabCreated: ((Tab) -> Void)? // Callback for when a new tab is created
    let session: Session
    let currentTab: Tab? // Current tab for positioning new tabs
    let webSearchResults: [WebSearchResult]?
    let webSearchQuery: String?
    let isWebSearchLoading: Bool
    let citations: [ClaudeCitation]?
    @Environment(\.modelContext) private var modelContext // Add model context
    
    init(session: Session, content: String, isStreaming: Bool, currentTab: Tab? = nil, onInAppLinkTapped: ((URL) -> Void)?, onTabCreated: ((Tab) -> Void)?, webSearchResults: [WebSearchResult]? = nil, webSearchQuery: String? = nil, isWebSearchLoading: Bool = false, citations: [ClaudeCitation]? = nil) {
        self.content = content
        self.isStreaming = isStreaming
        self.onInAppLinkTapped = onInAppLinkTapped
        self.onTabCreated = onTabCreated
        self.session = session
        self.currentTab = currentTab
        self.webSearchResults = webSearchResults
        self.webSearchQuery = webSearchQuery
        self.isWebSearchLoading = isWebSearchLoading
        self.citations = citations
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Display web search loading state or results
            if isWebSearchLoading && (webSearchResults?.isEmpty ?? true) {
                // Show loading view when search is in progress and no results yet
                WebSearchLoadingView(query: webSearchQuery ?? "")
            } else if let results = webSearchResults, !results.isEmpty {
                // Show results when available
                WebSearchResultView(
                    searchQuery: webSearchQuery,
                    results: results,
                    onResultTapped: { urlString in
                        openWebSearchResultInNewTab(urlString)
                    }
                )
            }
            
            ForEach(parseContent(), id: \.stableId) { contentBlock in
                switch contentBlock.type {
                case .markdown:
                    StreamingMarkdownView(
                        content: contentBlock.content,
                        onInAppLinkTapped: onInAppLinkTapped,
                        onCreateNewTab: { url, title in
                            createNewWebTab(url: url, title: title)
                        },
                        citations: citations,
                        isStreaming: isStreaming
                    )
                case .html:
                    if contentBlock.isComplete {
                        VStack(spacing: 8) {
                            // HTML content with buttons overlay
                            ZStack(alignment: .topTrailing) {
                                HTMLView(
                                    content: contentBlock.content, 
                                    enableHeightAdjustment: true, 
                                    onInAppLinkTapped: onInAppLinkTapped,
                                    onCreateNewTab: { url, title in
                                        createNewWebTab(url: url, title: title)
                                    }
                                )
                                
                                // Buttons overlay at top right
                                HStack(spacing: 8) {
                                    Button(action: {
                                        openResearchTabs(tabs: [
                                            TabRepresentation(type: .shopping, title: "Adidas Adizero Evo SL", url: nil, initialQuery: "Adidas Adizero Evo SL", htmlContent: nil),
                                            TabRepresentation(type: .shopping, title: "Under Armour Sonic 7 men's running shoes", url: nil, initialQuery: "Under Armour Sonic 7 men's running shoes", htmlContent: nil),
                                            TabRepresentation(type: .shopping, title: "Brooks Ghost 17 men's running shoes", url: nil, initialQuery: "Brooks Ghost 17 men's running shoes", htmlContent: nil),
                                            TabRepresentation(type: .shopping, title: "Nike Vomero 18 men's running shoes", url: nil, initialQuery: "Nike Vomero 18 men's running shoes", htmlContent: nil),
                                            TabRepresentation(type: .shopping, title: "Hoka Mach 6 men's running shoes", url: nil, initialQuery: "Hoka Mach 6 men's running shoes", htmlContent: nil),
                                            
                                        ])
                                    }) {
                                        HStack(spacing: 4) {
                                            Image(systemName: "rectangle.stack.fill.badge.plus")
                                            Text("Open 5 Research Tabs")
                                                .font(.body)
                                        }
                                        .foregroundColor(.blue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.thickMaterial)
                                        .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)

                                    Button(action: {
                                        openHTMLInNewTab(htmlContent: contentBlock.content)
                                    }) {
                                        HStack(spacing: 4) {
                                            Image(systemName: "plus.rectangle.fill.on.rectangle.fill")
                                            Text("Open in New Tab")
                                                .font(.body)
                                        }
                                        .foregroundColor(.blue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.thickMaterial)
                                        .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                            }
                        }
                    } else {
                        // Show loading indicator for incomplete HTML blocks
                        VStack(spacing: 8) {
                            HStack {
//                                ProgressView()
//                                    .progressViewStyle(CircularProgressViewStyle())
//                                    .scaleEffect(1)
                                DotLottieAnimation(fileName: "infinity", config: AnimationConfig(autoplay: true, loop: true)).view()
                                    .frame(width: 64, height: 64)
                                Text("Loading...")
                                    .font(.body)
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(8)
                        }
                    }
                }
            }
        }
    }
    
    private func parseContent() -> [ContentBlock] {
        let lines = content.components(separatedBy: .newlines)
        var blocks: [ContentBlock] = []
        var currentMarkdown = ""
        var currentHTML = ""
        var inHTMLBlock = false
        var blockIndex = 0
        
        for (_, line) in lines.enumerated() {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            if trimmedLine.hasPrefix("```html") {
                // Start of HTML block
                if !currentMarkdown.isEmpty {
                    blocks.append(ContentBlock(type: .markdown, content: currentMarkdown.trimmingCharacters(in: .whitespacesAndNewlines), isComplete: true, index: blockIndex))
                    blockIndex += 1
                    currentMarkdown = ""
                }
                inHTMLBlock = true
                continue
            } else if trimmedLine == "```" && inHTMLBlock {
                // End of HTML block
                inHTMLBlock = false
                if !currentHTML.isEmpty {
                    let htmlContent = currentHTML.trimmingCharacters(in: .whitespacesAndNewlines)
                    blocks.append(ContentBlock(type: .html, content: htmlContent, isComplete: true, index: blockIndex))
                    blockIndex += 1
                    currentHTML = ""
                }
                continue
            }
            
            if inHTMLBlock {
                currentHTML += line + "\n"
            } else {
                currentMarkdown += line + "\n"
            }
        }
        
        // Handle remaining content
        if !currentMarkdown.isEmpty {
            blocks.append(ContentBlock(type: .markdown, content: currentMarkdown.trimmingCharacters(in: .whitespacesAndNewlines), isComplete: true, index: blockIndex))
            blockIndex += 1
        }
        
        if inHTMLBlock && !currentHTML.isEmpty {
            // Incomplete HTML block
            let htmlContent = currentHTML.trimmingCharacters(in: .whitespacesAndNewlines)
            blocks.append(ContentBlock(type: .html, content: htmlContent, isComplete: false, index: blockIndex))
        }
        
        return blocks
    }
}

// MARK: - Content Block
struct ContentBlock {
    let type: ContentType
    let content: String
    let isComplete: Bool
    let index: Int // Position-based index for stable identity
    
    // Stable ID based on type and position - doesn't change during streaming
    var stableId: String {
        switch type {
        case .markdown:
            return "markdown-\(index)"
        case .html:
            return isComplete ? "html-complete-\(index)" : "html-incomplete-\(index)"
        }
    }
}

enum ContentType {
    case markdown
    case html
}

// MARK: - MixedContentView HTML Tab Creation Functions
extension MixedContentView {
    private func createNewWebTab(url: String, title: String) {
        // Perform tab creation asynchronously to prevent UI blocking
        Task.detached { @MainActor in
            let newTab = SessionManager.createTab(
                query: url,
                tabType: .web,
                modelContext: modelContext
            )
            newTab.title = title
            
            // Find the current tab's position and insert the new tab right after it
            if let currentTab = self.currentTab,
               let currentTabIndex = session.tabs.firstIndex(where: { $0.id == currentTab.id }) {
                // Set the new tab's sortIndex to be after the current tab
                newTab.sortIndex = currentTab.sortIndex + 1
                
                // Adjust sortIndex of all tabs that come after the current tab
                for existingTab in session.tabs {
                    if existingTab.sortIndex > currentTab.sortIndex {
                        existingTab.sortIndex += 1
                    }
                }
                
                // Insert the new tab after the current tab
                let insertIndex = min(currentTabIndex + 1, session.tabs.count)
                session.tabs.insert(newTab, at: insertIndex)
            } else {
                // Fallback: if we can't find current tab, append at the end
                newTab.sortIndex = (session.tabs.map { $0.sortIndex }.max() ?? -1) + 1
                session.tabs.append(newTab)
            }
            
            // Save to database asynchronously
            try? modelContext.save()
            
            // Start background loading for the new tab
            if let urlString = newTab.url {
                WebViewCache.shared.startBackgroundLoading(for: newTab, url: urlString)
            }
            
            onTabCreated?(newTab)
        }
    }
    
    private func openWebSearchResultInNewTab(_ urlString: String) {
        // Extract title from URL
        guard let url = URL(string: urlString) else { return }
        let title = url.host ?? urlString
        
        // Perform tab creation asynchronously to prevent UI blocking
        Task { @MainActor in
            let newTab = SessionManager.createTab(
                query: urlString,
                tabType: .web,
                modelContext: modelContext
            )
            newTab.title = title
            
            // Find the current tab's position and insert the new tab right after it
            if let currentTab = self.currentTab,
               let currentTabIndex = session.tabs.firstIndex(where: { $0.id == currentTab.id }) {
                // Set the new tab's sortIndex to be after the current tab
                newTab.sortIndex = currentTab.sortIndex + 1
                
                // Adjust sortIndex of all tabs that come after the current tab
                for existingTab in session.tabs {
                    if existingTab.sortIndex > currentTab.sortIndex {
                        existingTab.sortIndex += 1
                    }
                }
                
                // Insert the new tab after the current tab
                let insertIndex = min(currentTabIndex + 1, session.tabs.count)
                session.tabs.insert(newTab, at: insertIndex)
            } else {
                // Fallback: if we can't find current tab, append at the end
                newTab.sortIndex = (session.tabs.map { $0.sortIndex }.max() ?? -1) + 1
                session.tabs.append(newTab)
            }
            
            // Save to database
            try? modelContext.save()
            
            // Start background loading for the new tab
            if let urlString = newTab.url {
                WebViewCache.shared.startBackgroundLoading(for: newTab, url: urlString)
            }
            
            onTabCreated?(newTab)
        }
    }
    
    private func openHTMLInNewTab(htmlContent: String) {
        // Generate a title for the HTML tab
        let title = generateHTMLTitle(from: htmlContent)
        
        // Create a new HTML tab
        let newTab = SessionManager.createTab(
            query: title,
            tabType: .html,
            modelContext: modelContext
        )
        newTab.htmlContent = htmlContent
        
        // Find the current tab's position and insert the new tab right after it
        if let currentTab = self.currentTab,
           let currentTabIndex = session.tabs.firstIndex(where: { $0.id == currentTab.id }) {
            // Set the new tab's sortIndex to be after the current tab
            newTab.sortIndex = currentTab.sortIndex + 1
            
            // Adjust sortIndex of all tabs that come after the current tab
            for existingTab in session.tabs {
                if existingTab.sortIndex > currentTab.sortIndex {
                    existingTab.sortIndex += 1
                }
            }
            
            // Insert the new tab after the current tab
            let insertIndex = min(currentTabIndex + 1, session.tabs.count)
            session.tabs.insert(newTab, at: insertIndex)
        } else {
            // Fallback: if we can't find current tab, append at the end
            newTab.sortIndex = (session.tabs.map { $0.sortIndex }.max() ?? -1) + 1
            session.tabs.append(newTab)
        }
        
        // Save the model context
        try? modelContext.save()
        
        // Call the callback if provided
        onTabCreated?(newTab)
    }
    
    private func generateHTMLTitle(from htmlContent: String) -> String {
        // Try to extract a title from the HTML content
        if let titleMatch = htmlContent.range(of: "<title[^>]*>(.*?)</title>", options: [.regularExpression, .caseInsensitive]),
           let titleContent = htmlContent[titleMatch].range(of: ">.*<", options: .regularExpression) {
            let title = String(htmlContent[titleContent])
                .replacingOccurrences(of: ">", with: "")
                .replacingOccurrences(of: "<", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return title.isEmpty ? "HTML Content" : title
        }
        
        // Try to extract from h1 tags
        if let h1Match = htmlContent.range(of: "<h1[^>]*>(.*?)</h1>", options: [.regularExpression, .caseInsensitive]),
           let h1Content = htmlContent[h1Match].range(of: ">.*<", options: .regularExpression) {
            let title = String(htmlContent[h1Content])
                .replacingOccurrences(of: ">", with: "")
                .replacingOccurrences(of: "<", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return title.isEmpty ? "HTML Content" : title
        }
        
        // Default title
        return "HTML Content"
    }

    private func openResearchTabs(tabs: [TabRepresentation]) {        
        for tabRep in tabs {
            let newTab = SessionManager.createTab(
                query: tabRep.initialQuery ?? tabRep.title ?? "",
                tabType: tabRep.type,
                modelContext: modelContext
            )
            
            // Set additional properties if they exist
            if let url = tabRep.url {
                newTab.url = url
            }
            if let htmlContent = tabRep.htmlContent {
                newTab.htmlContent = htmlContent
            }
            if let title = tabRep.title {
                newTab.title = title
            }
            
            // Add the new tab to the session
            session.tabs.append(newTab)
        }
        
        // Save the model context
        try? modelContext.save()
    }
}
