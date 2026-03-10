//
//  StreamingHTMLView.swift
//  slate
//
//  Created by Kuldeep Kapade on 7/9/25.
//

import SwiftUI
import WebKit

struct StreamingHTMLView: View {
    let content: String
    @State private var webViewFailed = false
    @State private var webViewLoaded = false
    @State private var loadingTimeout = false
    
    var body: some View {
        Group {
            if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if webViewFailed || loadingTimeout {
                    // Fallback to simple text if WebView fails or times out
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundColor(.orange)
                            Text(loadingTimeout ? "HTML rendering timed out" : "HTML Content (WebView failed to load):")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        ScrollView {
                            Text(content)
                                .font(.system(size: 12))
                                .foregroundColor(.primary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 400)
                    }
                    .padding(12)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                } else {
                    StreamingHTMLViewRepresentable(
                        content: processStreamingHTML(content),
                        onWebViewFailed: { failed in
                            webViewFailed = failed
                        },
                        onWebViewLoaded: { loaded in
                            webViewLoaded = loaded
                            if loaded {
                                loadingTimeout = false
                            }
                        }
                    )
                    .frame(minHeight: 400, maxHeight: .infinity)
                    .onAppear {
                        // Set a timeout for WebView loading
                        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                            if !webViewLoaded {
                                loadingTimeout = true
                                print("StreamingHTMLView: WebView loading timed out")
                            }
                        }
                    }
                }
            } else {
                // Show a placeholder when content is empty
                VStack {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Loading content...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                }
                .frame(height: 200)
                .frame(maxWidth: .infinity)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
            }
        }
    }
    
    /// Processes streaming HTML content to handle incomplete HTML gracefully
    private func processStreamingHTML(_ content: String) -> String {
        print("StreamingHTMLView: Processing content with length: \(content.count)")
        print("StreamingHTMLView: Content starts with: \(String(content.prefix(100)))")
        
        // If content is too short, it might be incomplete
        if content.count < 50 {
            print("StreamingHTMLView: Content too short, might be incomplete")
            return content
        }
        
        var processedContent = content
        
        // Handle incomplete HTML tags
        processedContent = fixIncompleteHTMLTags(processedContent)
        
        // Handle incomplete attributes
        processedContent = fixIncompleteAttributes(processedContent)
        
        // Handle incomplete CSS
        processedContent = fixIncompleteCSS(processedContent)
        
        // Handle incomplete JavaScript
        processedContent = fixIncompleteJS(processedContent)
        
        // Handle incomplete content blocks (like product cards)
        processedContent = fixIncompleteContentBlocks(processedContent)
        
        // Wrap in a proper HTML document structure if not already wrapped
        processedContent = wrapInHTMLDocument(processedContent)
        
        // Ensure the HTML is valid
        processedContent = ensureValidHTML(processedContent)
        
        print("StreamingHTMLView: Final processed content length: \(processedContent.count)")
        
        return processedContent
    }
    
    private func ensureValidHTML(_ content: String) -> String {
        var result = content
        
        // Ensure we have proper DOCTYPE
        if !result.lowercased().contains("<!doctype") {
            result = "<!DOCTYPE html>\n" + result
        }
        
        // Ensure we have html, head, and body tags
        if !result.lowercased().contains("<html") {
            result = result.replacingOccurrences(of: "<!DOCTYPE html>", with: "<!DOCTYPE html>\n<html>")
            if !result.contains("</html>") {
                result += "\n</html>"
            }
        }
        
        // Ensure we have head and body tags
        if !result.lowercased().contains("<head") {
            let headContent = """
            <head>
                <meta charset="UTF-8">
                <meta name="viewport" content="width=device-width, initial-scale=1.0">
                <title>Shopping Content</title>
            </head>
            """
            result = result.replacingOccurrences(of: "<html>", with: "<html>\n" + headContent)
        }
        
        if !result.lowercased().contains("<body") {
            // Find where to insert body tag
            if let headEnd = result.range(of: "</head>") {
                let bodyStart = result.index(after: headEnd.upperBound)
                result.insert(contentsOf: "\n<body>\n", at: bodyStart)
            } else {
                // If no head tag, wrap content in body
                if let htmlStart = result.range(of: "<html>") {
                    let insertPoint = result.index(after: htmlStart.upperBound)
                    result.insert(contentsOf: "\n<body>\n", at: insertPoint)
                }
            }
            
            if !result.contains("</body>") {
                result += "\n</body>"
            }
        }
        
        return result
    }
    
    private func fixIncompleteHTMLTags(_ content: String) -> String {
        var result = content
        
        // Track open tags to auto-close them
        var openTags: [String] = []
        
        // Simple regex pattern matching for HTML tags
        let tagPattern = #"<(\/?)([\w-]+)(?:\s[^>]*)?>"#
        
        do {
            let regex = try NSRegularExpression(pattern: tagPattern, options: [])
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            
            for match in matches {
                if match.numberOfRanges >= 3 {
                    let isClosingRange = match.range(at: 1)
                    let tagNameRange = match.range(at: 2)
                    
                    if let isClosingNSRange = Range(isClosingRange, in: result),
                       let tagNameNSRange = Range(tagNameRange, in: result) {
                        let isClosing = String(result[isClosingNSRange]) == "/"
                        let tagName = String(result[tagNameNSRange])
                        
                        // Skip self-closing tags
                        let selfClosingTags = ["br", "hr", "img", "input", "meta", "link", "area", "base", "col", "embed", "source", "track", "wbr"]
                        if selfClosingTags.contains(tagName.lowercased()) {
                            continue
                        }
                        
                        if isClosing {
                            // Remove from open tags
                            if let index = openTags.lastIndex(of: tagName) {
                                openTags.remove(at: index)
                            }
                        } else {
                            // Add to open tags
                            openTags.append(tagName)
                        }
                    }
                }
            }
        } catch {
            // If regex fails, continue with basic processing
        }
        
        // Handle incomplete opening tag at the end
        if result.hasSuffix("<") {
            if let lastIndex = result.lastIndex(of: "<") {
                result = String(result[..<lastIndex])
            }
        }
        
        // Handle incomplete closing tag
        if result.contains("</") {
            let components = result.components(separatedBy: "</")
            if let lastComponent = components.last, !lastComponent.contains(">") {
                // Remove the incomplete closing tag
                result = components.dropLast().joined(separator: "</")
            }
        }
        
        // Auto-close remaining open tags
        for tagName in openTags.reversed() {
            result += "</\(tagName)>"
        }
        
        return result
    }
    
    private func fixIncompleteAttributes(_ content: String) -> String {
        var result = content
        
        // Fix incomplete attribute values (e.g., href="incomplete)
        let incompleteAttrPattern = #"(\w+)="([^"]*?)$"#
        
        do {
            let regex = try NSRegularExpression(pattern: incompleteAttrPattern, options: [])
            if let match = regex.firstMatch(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count)) {
                if let matchRange = Range(match.range, in: result) {
                    // Remove the incomplete attribute
                    result = String(result[..<matchRange.lowerBound])
                }
            }
        } catch {
            // If regex fails, continue with basic processing
        }
        
        return result
    }
    
    private func fixIncompleteCSS(_ content: String) -> String {
        var result = content
        
        // Handle incomplete CSS blocks
        let cssPattern = #"<style[^>]*>(.*?)(<\/style>|$)"#
        
        do {
            let regex = try NSRegularExpression(pattern: cssPattern, options: [.dotMatchesLineSeparators])
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            
            for match in matches.reversed() {
                if match.numberOfRanges >= 2 {
                    let cssContentRange = match.range(at: 1)
                    if let cssContentNSRange = Range(cssContentRange, in: result) {
                        let cssContent = String(result[cssContentNSRange])
                        
                        // Count open and close braces
                        let openBraces = cssContent.filter { $0 == "{" }.count
                        let closeBraces = cssContent.filter { $0 == "}" }.count
                        
                        if openBraces > closeBraces {
                            // Add missing closing braces
                            let missingBraces = String(repeating: "}", count: openBraces - closeBraces)
                            let updatedCSS = cssContent + missingBraces
                            
                            if let fullMatchRange = Range(match.range, in: result) {
                                let replacement = String(result[fullMatchRange]).replacingOccurrences(
                                    of: cssContent,
                                    with: updatedCSS
                                )
                                result = result.replacingCharacters(in: fullMatchRange, with: replacement)
                            }
                        }
                    }
                }
            }
        } catch {
            // If regex fails, continue with basic processing
        }
        
        return result
    }
    
    private func fixIncompleteJS(_ content: String) -> String {
        var result = content
        
        // Handle incomplete JavaScript blocks
        let jsPattern = #"<script[^>]*>(.*?)(<\/script>|$)"#
        
        do {
            let regex = try NSRegularExpression(pattern: jsPattern, options: [.dotMatchesLineSeparators])
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            
            for match in matches.reversed() {
                if match.numberOfRanges >= 2 {
                    let jsContentRange = match.range(at: 1)
                    if let jsContentNSRange = Range(jsContentRange, in: result) {
                        let jsContent = String(result[jsContentNSRange])
                        
                        // Basic JS completion - close incomplete strings and functions
                        var processedJS = jsContent
                        
                        // Count quotes to close incomplete strings
                        let singleQuotes = processedJS.filter { $0 == "'" }.count
                        let doubleQuotes = processedJS.filter { $0 == "\"" }.count
                        
                        if singleQuotes % 2 != 0 {
                            processedJS += "'"
                        }
                        if doubleQuotes % 2 != 0 {
                            processedJS += "\""
                        }
                        
                        // Count braces and parentheses
                        let openBraces = processedJS.filter { $0 == "{" }.count
                        let closeBraces = processedJS.filter { $0 == "}" }.count
                        let openParens = processedJS.filter { $0 == "(" }.count
                        let closeParens = processedJS.filter { $0 == ")" }.count
                        
                        if openBraces > closeBraces {
                            processedJS += String(repeating: "}", count: openBraces - closeBraces)
                        }
                        if openParens > closeParens {
                            processedJS += String(repeating: ")", count: openParens - closeParens)
                        }
                        
                        if let fullMatchRange = Range(match.range, in: result) {
                            let replacement = String(result[fullMatchRange]).replacingOccurrences(
                                of: jsContent,
                                with: processedJS
                            )
                            result = result.replacingCharacters(in: fullMatchRange, with: replacement)
                        }
                    }
                }
            }
        } catch {
            // If regex fails, continue with basic processing
        }
        
        return result
    }
    
    private func fixIncompleteContentBlocks(_ content: String) -> String {
        var result = content
        
        // Handle incomplete product cards and other content blocks
        let incompleteCardPattern = #"<div class="product-card">(.*?)$"#
        
        do {
            let regex = try NSRegularExpression(pattern: incompleteCardPattern, options: [.dotMatchesLineSeparators])
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: result.utf16.count))
            
            for match in matches.reversed() {
                if match.numberOfRanges >= 2 {
                    let cardContentRange = match.range(at: 1)
                    if let cardContentNSRange = Range(cardContentRange, in: result) {
                        let cardContent = String(result[cardContentNSRange])
                        
                        // Add placeholder content for incomplete cards
                        let placeholderContent = """
                        <div class="product-card-placeholder">
                            <div class="loading"></div>
                            <p>Loading product details...</p>
                        </div>
                        """
                        
                        if let fullMatchRange = Range(match.range, in: result) {
                            let replacement = String(result[fullMatchRange]) + placeholderContent + "</div>"
                            result = result.replacingCharacters(in: fullMatchRange, with: replacement)
                        }
                    }
                }
            }
        } catch {
            // If regex fails, continue with basic processing
        }
        
        return result
    }
    
    private func wrapInHTMLDocument(_ content: String) -> String {
        // Check if content is already a complete HTML document
        if content.lowercased().contains("<!doctype") || content.lowercased().contains("<html") {
            // If it's a complete HTML document, extract just the body content
            if let bodyStart = content.range(of: "<body", options: .caseInsensitive),
               let bodyEnd = content.range(of: "</body>", options: .caseInsensitive) {
                let extractedBodyContent = String(content[bodyStart.upperBound..<bodyEnd.lowerBound])
                    .replacingOccurrences(of: ">", with: "", options: [], range: nil)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                
                // Create a new HTML document with our styling and the extracted body content
                return createStyledHTMLDocument(extractedBodyContent)
            } else {
                // If it's HTML but no body tags, wrap it in our styled document
                return createStyledHTMLDocument(content)
            }
        }
        
        // Create a styled HTML wrapper with shopping-specific CSS
        return createStyledHTMLDocument(content)
    }
    
    private func createStyledHTMLDocument(_ bodyContent: String) -> String {
        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
                body {
                    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;
                    line-height: 1.6;
                    color: #333;
                    max-width: 100%;
                    margin: 0;
                    padding: 16px;
                    background-color: white;
                }
                
                * {
                    box-sizing: border-box;
                }
                
                .product-grid {
                    display: grid;
                    grid-template-columns: repeat(auto-fill, minmax(250px, 1fr));
                    gap: 16px;
                    margin: 16px 0;
                }
                
                .product-card {
                    border: 1px solid #e1e1e1;
                    border-radius: 8px;
                    padding: 16px;
                    background: white;
                    box-shadow: 0 2px 4px rgba(0,0,0,0.1);
                    transition: transform 0.2s;
                }
                
                .product-card:hover {
                    transform: translateY(-2px);
                    box-shadow: 0 4px 8px rgba(0,0,0,0.15);
                }
                
                .product-card-placeholder {
                    display: flex;
                    flex-direction: column;
                    align-items: center;
                    justify-content: center;
                    min-height: 200px;
                    color: #666;
                    font-style: italic;
                }
                
                .product-image {
                    width: 100%;
                    height: 200px;
                    object-fit: cover;
                    border-radius: 4px;
                    margin-bottom: 8px;
                }
                
                .product-title {
                    font-weight: 600;
                    margin-bottom: 8px;
                    color: #1a1a1a;
                }
                
                .product-price {
                    font-size: 1.2em;
                    font-weight: 700;
                    color: #007AFF;
                    margin-bottom: 8px;
                }
                
                .product-rating {
                    display: flex;
                    align-items: center;
                    gap: 4px;
                    margin-bottom: 8px;
                }
                
                .product-description {
                    color: #666;
                    font-size: 0.9em;
                    margin-bottom: 12px;
                }
                
                .btn {
                    display: inline-block;
                    padding: 8px 16px;
                    border: none;
                    border-radius: 4px;
                    text-decoration: none;
                    cursor: pointer;
                    font-weight: 500;
                    transition: background-color 0.2s;
                }
                
                .btn-primary {
                    background-color: #007AFF;
                    color: white;
                }
                
                .btn-primary:hover {
                    background-color: #0056b3;
                }
                
                .comparison-table {
                    width: 100%;
                    border-collapse: collapse;
                    margin: 16px 0;
                }
                
                .comparison-table th,
                .comparison-table td {
                    border: 1px solid #e1e1e1;
                    padding: 12px;
                    text-align: left;
                }
                
                .comparison-table th {
                    background-color: #f8f9fa;
                    font-weight: 600;
                }
                
                .highlight {
                    background-color: #fff3cd;
                    padding: 2px 4px;
                    border-radius: 3px;
                }
                
                .loading {
                    display: inline-block;
                    width: 16px;
                    height: 16px;
                    border: 2px solid #f3f3f3;
                    border-top: 2px solid #007AFF;
                    border-radius: 50%;
                    animation: spin 1s linear infinite;
                }
                
                @keyframes spin {
                    0% { transform: rotate(0deg); }
                    100% { transform: rotate(360deg); }
                }
                
                a {
                    color: #007AFF;
                    text-decoration: none;
                }
                
                a:hover {
                    text-decoration: underline;
                }
                
                /* Streaming-specific styles */
                .streaming-content {
                    opacity: 0.8;
                    transition: opacity 0.3s ease;
                }
                
                .streaming-content.complete {
                    opacity: 1;
                }
                
                /* Responsive design for better mobile experience */
                @media (max-width: 768px) {
                    .product-grid {
                        grid-template-columns: 1fr;
                    }
                    
                    body {
                        padding: 8px;
                    }
                }
            </style>
        </head>
        <body>
            \(bodyContent)
        </body>
        </html>
        """
    }
}

struct StreamingHTMLViewRepresentable: NSViewRepresentable {
    let content: String
    var onWebViewFailed: ((Bool) -> Void)?
    var onWebViewLoaded: ((Bool) -> Void)?
    
    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = false
        configuration.preferences.plugInsEnabled = false
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.setValue(true, forKey: "drawsBackground") // Enable background
        
        // Set a minimum frame size to ensure the WebView is visible
        webView.frame = CGRect(x: 0, y: 0, width: 600, height: 400)
        
        // Add debugging
        print("StreamingHTMLView: Creating WebView with frame: \(webView.frame)")
        
        return webView
    }
    
    func updateNSView(_ webView: WKWebView, context: Context) {
        // Only update if content is significantly different to avoid excessive reloading
        let currentContent = context.coordinator.lastLoadedContent ?? ""
        
        // Check if content is meaningfully different (more than just a few characters)
        let contentDifference = abs(content.count - currentContent.count)
        let isSignificantlyDifferent = contentDifference > 200 || 
                                    (content.count > 2000 && contentDifference > 100) ||
                                    !content.hasPrefix(currentContent.prefix(min(500, currentContent.count)))
        
        print("StreamingHTMLView: Content length: \(content.count), previous: \(currentContent.count), difference: \(contentDifference)")
        
        if isSignificantlyDifferent && content.count > 100 && !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            print("StreamingHTMLView: Loading updated content")
            print("StreamingHTMLView: HTML content preview (first 500 chars): \(String(content.prefix(500)))")
            
            // Cancel any pending update
            context.coordinator.pendingUpdateTask?.cancel()
            
            // Debounce the update to avoid excessive reloading during streaming
            let task = DispatchWorkItem {
                context.coordinator.lastLoadedContent = content
                context.coordinator.onWebViewFailed = onWebViewFailed
                context.coordinator.onWebViewLoaded = onWebViewLoaded
                
                // Load HTML content with proper base URL
                let baseURL = URL(string: "https://localhost")
                
                // Load the actual content directly (skip the test HTML for now)
                print("StreamingHTMLView: Loading actual content")
                webView.loadHTMLString(content, baseURL: baseURL)
            }
            
            context.coordinator.pendingUpdateTask = task
            
            // Debounce updates by 1 second to avoid excessive reloading during streaming
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: task)
        } else {
            print("StreamingHTMLView: Skipping update - content not significantly different")
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, WKNavigationDelegate {
        var lastLoadedContent: String?
        var onWebViewFailed: ((Bool) -> Void)?
        var onWebViewLoaded: ((Bool) -> Void)?
        var pendingUpdateTask: DispatchWorkItem?
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Allow initial load, but handle external links
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url {
                    // Open external links in default browser
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("StreamingHTMLView: Navigation finished successfully")
            print("StreamingHTMLView: WebView frame: \(webView.frame)")
            print("StreamingHTMLView: WebView isHidden: \(webView.isHidden)")
            
            // Since JavaScript is disabled, we'll assume success if navigation completed
            // The WebView should render the HTML content properly
            print("StreamingHTMLView: Assuming content loaded successfully")
            onWebViewLoaded?(true)
            onWebViewFailed?(false)
        }
        
        private func verifyContentLoaded(_ webView: WKWebView) {
            // Since JavaScript is disabled, we can't use evaluateJavaScript
            // Instead, we'll rely on the navigation completion
            print("StreamingHTMLView: Content verification skipped (JavaScript disabled)")
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("StreamingHTMLView: Navigation failed with error: \(error)")
            onWebViewFailed?(true)
            onWebViewLoaded?(false)
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("StreamingHTMLView: Provisional navigation failed with error: \(error)")
            onWebViewFailed?(true)
            onWebViewLoaded?(false)
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            print("StreamingHTMLView: Started loading content")
        }
    }
}

// MARK: - Preview
#Preview {
    VStack(alignment: .leading, spacing: 16) {
        StreamingHTMLView(content: """
        <div style="padding: 20px; background: white; border-radius: 8px;">
            <h2 style="color: #007AFF;">Test HTML Rendering</h2>
            <p>This is a test of HTML rendering in the shopping view.</p>
            <div class="product-card">
                <h3 class="product-title">Test Product</h3>
                <div class="product-price">$99.99</div>
                <a href="#" class="btn btn-primary">Buy Now</a>
            </div>
        </div>
        """)
    }
    .frame(height: 400)
    .padding()
}