//
//  StreamingMarkdownView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif
import MarkdownUI

struct StreamingMarkdownView: View {
    let content: String
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    let onCreateNewTab: ((String, String) -> Void)? // Callback for creating new tabs
    let citations: [ClaudeCitation]? // Optional citations for hover cards
    let isStreaming: Bool // Whether content is still being streamed
    // MARK: Interaction guards
    // - isProcessingTap throttles rapid taps inside OpenURLAction to avoid re-entrancy
    //   and duplicate work on the main thread during link handling.
    // - recentlyActivated temporarily disables text selection after app activation.
    //   Rationale: AppKit's NSTextView can occasionally hang on the first click
    //   immediately after the app becomes active when selection and link handling overlap.
    //   Briefly disabling selection avoids that contention. See activation handler below.
    @State private var isProcessingTap: Bool = false // Throttle rapid taps to avoid re-entrancy
    @State private var recentlyActivated: Bool = false // Briefly disable selection after app activation
    
    init(content: String, onInAppLinkTapped: ((URL) -> Void)? = nil, onCreateNewTab: ((String, String) -> Void)? = nil, citations: [ClaudeCitation]? = nil, isStreaming: Bool = false) {
        self.content = content
        self.onInAppLinkTapped = onInAppLinkTapped
        self.onCreateNewTab = onCreateNewTab
        self.citations = citations
        self.isStreaming = isStreaming
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let citations = citations, !citations.isEmpty {
                // Full markdown rendering with citations
                renderContentWithCitations(content: processStreamingContent(content), citations: citations)
            } else {
                // Regular markdown rendering (works for both streaming and non-streaming)
                let md = Markdown(processStreamingContent(content))
                    .markdownTheme(.gitHub)
                    .environment(\.openURL, OpenURLAction { url in
                        handleLinkClick(url: url.absoluteString, title: url.host ?? url.lastPathComponent)
                        return .handled
                    })
                Group {
                    if recentlyActivated {
                        // Avoid NSTextView first-click contention right after app activation
                        md.textSelection(.disabled)
                    } else {
                        md.textSelection(.enabled)
                    }
                }
            }
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Workaround for rare AppKit hang on first click after activation:
            // disable selection for a short window, then re-enable. If needed,
            // the 0.5s window can be tuned. An alternative is a one-shot guard
            // on just the first tap instead of a timer.
            recentlyActivated = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                recentlyActivated = false
            }
        }
        #endif
    }
    
    /// Renders content with interactive citation markers
    private func renderContentWithCitations(content: String, citations: [ClaudeCitation]) -> some View {
        // Citations are already inserted during streaming by AIChatView
        // Just render the content and handle link clicks
        // Precompute fast lookup for citations by URL to avoid O(n) scans on the main thread
        let citationByURL: [String: ClaudeCitation] = {
            var map: [String: ClaudeCitation] = [:]
            map.reserveCapacity(citations.count)
            for c in citations {
                if let u = c.url, !u.isEmpty { map[u] = c }
            }
            return map
        }()
        let md = Markdown(content)
            .markdownTheme(.gitHub)
            .environment(\.openURL, OpenURLAction { url in
                // Throttle rapid successive taps to prevent duplicate work
                if isProcessingTap { return .handled }
                isProcessingTap = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { isProcessingTap = false }
                
                // Handle citation URLs (direct URLs from citations)
                if let citation = citationByURL[url.absoluteString] {
                    // Dispatch asynchronously to avoid blocking the OpenURLAction handler
                    Task { @MainActor in
                        handleCitationTap(citation)
                    }
                    return .handled
                }
                
                // Dispatch asynchronously to avoid blocking the OpenURLAction handler
                Task { @MainActor in
                    handleLinkClick(url: url.absoluteString, title: url.host ?? url.lastPathComponent)
                }
                return .handled
            })
        return Group {
            if recentlyActivated {
                // Avoid NSTextView first-click contention right after app activation
                md.textSelection(.disabled)
            } else {
                md.textSelection(.enabled)
            }
        }
    }
    
    
    private func handleCitationTap(_ citation: ClaudeCitation) {
        // Open citation URL in a new tab in the session
        guard let urlString = citation.url else { return }
        
        let title = citation.title ?? {
            if let url = URL(string: urlString) {
                return url.host ?? url.lastPathComponent
            }
            return urlString
        }()
        
        // Use the onCreateNewTab callback to open in a new tab
        onCreateNewTab?(urlString, title)
    }
    
    
    private func handleLinkClick(url: String, title: String) {
        guard let urlObj = URL(string: url) else { return }
        
        // Handle slate:// links
        if urlObj.scheme == "slate" {
            onInAppLinkTapped?(urlObj)
            return
        }
        
        // Handle external links by creating new tabs
        if urlObj.scheme == "http" || urlObj.scheme == "https" {
            let urlString = urlObj.absoluteString
            let linkTitle = urlObj.host ?? (urlObj.lastPathComponent.isEmpty ? urlString : urlObj.lastPathComponent)
            onCreateNewTab?(urlString, linkTitle)
        }
    }
    
    /// Processes streaming content to handle incomplete markdown gracefully
    private func processStreamingContent(_ content: String) -> String {
        var processedContent = content
        
        // Handle incomplete code blocks
        if processedContent.contains("```") && !processedContent.components(separatedBy: "```").count.isMultiple(of: 2) {
            // Add closing backticks if missing
            processedContent += "\n```"
        }
        
        // Handle incomplete inline code
        let backtickCount = processedContent.filter { $0 == "`" }.count
        if backtickCount % 2 != 0 {
            processedContent += "`"
        }
        
        // Handle incomplete lists
        let lines = processedContent.components(separatedBy: .newlines)
        var processedLines: [String] = []
        
        for (index, line) in lines.enumerated() {
            var processedLine = line
            
            // Handle incomplete task lists
            if line.matches(of: /^(\s*)- \[ \s*$/).count > 0 {
                processedLine = line.replacingOccurrences(of: "- [ ", with: "- [ ] ")
            }
            
            // Handle incomplete numbered lists
            if line.matches(of: /^(\s*)\d+\.\s*$/).count > 0 {
                processedLine = line + " "
            }
            
            processedLines.append(processedLine)
        }
        
        var result = processedLines.joined(separator: "\n")
        
        // Handle markdown that needs proper line breaks
        if !result.isEmpty {
            // Check if content starts with a heading pattern (with or without space after #)
            if result.matches(of: /^#+\s*/).count > 0 {
                result = "\n" + result
            }
            
            // Check if content starts with other markdown elements, ensure proper spacing
            if result.matches(of: /^[-*+]\s*/).count > 0 || // Unordered lists
               result.matches(of: /^\d+\.\s*/).count > 0 || // Ordered lists
               result.matches(of: /^>\s*/).count > 0 || // Blockquotes
               result.matches(of: /^`{3,}/).count > 0 { // Code blocks
                result = "\n" + result
            }
            
            // Handle headings that appear after existing text (not at the very beginning)
            // This handles cases like "Some text.# Heading" -> "Some text.\n# Heading"
            if result.contains(".#") {
                result = result.replacingOccurrences(of: ".#", with: ".\n#")
            }
            
            // Handle other markdown elements that might appear after text
            if result.contains(".-") {
                result = result.replacingOccurrences(of: ".-", with: ".\n-")
            }
            if result.contains(".*") {
                result = result.replacingOccurrences(of: ".*", with: ".\n*")
            }
            if result.contains(".+") {
                result = result.replacingOccurrences(of: ".+", with: ".\n+")
            }
            if result.contains(".>") {
                result = result.replacingOccurrences(of: ".>", with: ".\n>")
            }
        }
        
        return result
    }
}

// MARK: - Preview
#Preview {
    VStack(alignment: .leading, spacing: 16) {
        StreamingMarkdownView(
            content: """
            # Hello World
            
            This is **bold** and *italic* text.
            
            Here are some links:
            - [Apple](https://www.apple.com)
            - [Google](https://www.google.com)
            - [Slate Product Search](slate://product/q=MacBook Pro)
            
            ```swift
            func hello() {
                print("Hello, World!")
            }
            ```
            
            - [ ] Task 1
            - [x] Task 2
            - [ ] Task 3
            
            1. First item
            2. Second item
            3. Third item
            
            | Column 1 | Column 2 |
            |----------|----------|
            | Data 1   | Data 2   |
            | Data 3   | Data 4   |
            """,
            onInAppLinkTapped: { url in
                print("Preview: In-app link tapped: \(url)")
            },
            onCreateNewTab: { url, title in
                print("Preview: Would create new tab with URL: \(url), title: \(title)")
            }
        )
    }
    .padding()
}
