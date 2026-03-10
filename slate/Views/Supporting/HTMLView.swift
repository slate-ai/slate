//
//  HTMLView.swift
//  slate
//
//  Created by Kuldeep Kapade on 7/9/25.
//

import SwiftUI
import WebKit

struct HTMLView: View {
    let content: String
    let enableHeightAdjustment: Bool // New parameter to control height adjustment
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    let onCreateNewTab: ((String, String) -> Void)? // New callback for creating new tabs
    @State var contentHeight: CGFloat = 600
    @State private var webViewFailed = false
    @State private var webViewLoaded = false
    
    init(content: String, enableHeightAdjustment: Bool = true, onInAppLinkTapped: ((URL) -> Void)? = nil, onCreateNewTab: ((String, String) -> Void)? = nil) {
        self.content = content
        self.enableHeightAdjustment = enableHeightAdjustment
        self.onInAppLinkTapped = onInAppLinkTapped
        self.onCreateNewTab = onCreateNewTab
    }
    
    var body: some View {
        Group {
            if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if webViewFailed {
                    // Fallback to simple text if WebView fails
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundColor(.orange)
                            Text("HTML Content (WebView failed to load):")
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
                    HTMLViewRepresentable(
                        content: processHTML(content),
                        contentHeight: $contentHeight,
                        enableHeightAdjustment: enableHeightAdjustment,
                        onInAppLinkTapped: onInAppLinkTapped,
                        onCreateNewTab: onCreateNewTab,
                        onWebViewFailed: { failed in
                            webViewFailed = failed
                        },
                        onWebViewLoaded: { loaded in
                            webViewLoaded = loaded
                        }
                    )
                    .padding(0)
                    .frame(height: enableHeightAdjustment ? contentHeight : .infinity)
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
    
    /// Processes HTML content to ensure it's properly formatted
    private func processHTML(_ content: String) -> String {
        print("HTMLView: Processing content with length: \(content.count)")
        
        var processedContent = content
        
        // Wrap in a proper HTML document structure if not already wrapped
        processedContent = wrapInHTMLDocument(processedContent)
        
        print("HTMLView: Final processed content length: \(processedContent.count)")
        
        return processedContent
    }
    
    private func wrapInHTMLDocument(_ content: String) -> String {
        // If content is already a complete HTML document with <html and <body, just return as-is
        if content.lowercased().contains("<html") && content.lowercased().contains("<body") {
            print("HTMLView: Detected complete HTML document, returning as-is. Preview: \(String(content.prefix(300)))")
            return content
        }
        // If content is already a complete HTML document, extract just the body content
        if content.lowercased().contains("<!doctype") || content.lowercased().contains("<html") {
            if let bodyStart = content.range(of: "<body", options: .caseInsensitive),
               let bodyEnd = content.range(of: "</body>", options: .caseInsensitive) {
                let extractedBodyContent = String(content[bodyStart.upperBound..<bodyEnd.lowerBound])
                    .replacingOccurrences(of: ">", with: "", options: [], range: nil)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return createStyledHTMLDocument(extractedBodyContent)
            } else {
                return createStyledHTMLDocument(content)
            }
        }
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
                
                a {
                    color: #007AFF;
                    text-decoration: none;
                }
                
                a:hover {
                    text-decoration: underline;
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

struct HTMLViewRepresentable: NSViewRepresentable {
    let content: String
    @Binding var contentHeight: CGFloat
    let enableHeightAdjustment: Bool
    let onInAppLinkTapped: ((URL) -> Void)? // New parameter for in-app links
    let onCreateNewTab: ((String, String) -> Void)? // New parameter for creating new tabs
    var onWebViewFailed: ((Bool) -> Void)?
    var onWebViewLoaded: ((Bool) -> Void)?
    
    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = enableHeightAdjustment  // Only enable JS if height adjustment is needed
        configuration.preferences.plugInsEnabled = false
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.setValue(true, forKey: "drawsBackground") // Enable background
        
        // Set a reasonable initial frame size
        webView.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        
        print("HTMLView: Creating WebView with frame: \(webView.frame)")
        
        return webView
    }
    
    func updateNSView(_ webView: WKWebView, context: Context) {
        // Only update if content is different
        let currentContent = context.coordinator.lastLoadedContent ?? ""
        
        if content != currentContent && !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            print("HTMLView: Loading content with length: \(content.count)")
            print("HTMLView: HTML content preview (first 500 chars): \(String(content.prefix(500)))")
            
            context.coordinator.lastLoadedContent = content
            context.coordinator.onWebViewFailed = onWebViewFailed
            context.coordinator.onWebViewLoaded = onWebViewLoaded
            context.coordinator.contentHeight = $contentHeight
            context.coordinator.enableHeightAdjustment = enableHeightAdjustment
            context.coordinator.onInAppLinkTapped = onInAppLinkTapped
            context.coordinator.onCreateNewTab = onCreateNewTab
            
            // Load HTML content with proper base URL
            let baseURL = URL(string: "https://localhost")
            webView.loadHTMLString(content, baseURL: baseURL)
        } else {
            print("HTMLView: Skipping update - content not different or empty")
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, WKNavigationDelegate {
        var lastLoadedContent: String?
        var onWebViewFailed: ((Bool) -> Void)?
        var onWebViewLoaded: ((Bool) -> Void)?
        var contentHeight: Binding<CGFloat>?
        var enableHeightAdjustment: Bool = true
        var onInAppLinkTapped: ((URL) -> Void)? // New property for in-app links
        var onCreateNewTab: ((String, String) -> Void)? // New property for creating new tabs
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Handle slate:// links
            if let url = navigationAction.request.url, url.scheme == "slate" {
                print("HTMLView: Deciding policy for slate:// link: \(url)")
                onInAppLinkTapped?(url)
                decisionHandler(.cancel)
                return
            }
            
            // Handle external links by creating new tabs in the same session
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url {
                    print("HTMLView: Handling external link: \(url)")
                    
                    // Create a new web tab with the URL
                    let urlString = url.absoluteString
                    let title = url.host ?? (url.lastPathComponent.isEmpty ? url.absoluteString : url.lastPathComponent)
                    
                    onCreateNewTab?(urlString, title)
                }
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("HTMLView: Navigation finished successfully")
            print("HTMLView: WebView frame: \(webView.frame)")
            print("HTMLView: WebView isHidden: \(webView.isHidden)")
            print("HTMLView: WebView alpha: \(webView.alphaValue)")
            print("HTMLView: WebView bounds: \(webView.bounds)")
            
            // Only measure height if height adjustment is enabled
            if enableHeightAdjustment {
                // Add a small delay to ensure content is fully rendered before measuring
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    // Use a more reliable method to measure content height
                    let heightScript = """
                    (function() {
                        var body = document.body;
                        var html = document.documentElement;
                        var height = Math.max(
                            body.scrollHeight, body.offsetHeight, 
                            html.clientHeight, html.scrollHeight, html.offsetHeight
                        );
                        return height;
                    })();
                    """
                    
                    webView.evaluateJavaScript(heightScript) { result, error in
                        if let error = error {
                            print("HTMLView: JavaScript evaluation error: \(error)")
                        }
                        
                        let minHeight: CGFloat = 200
                        let maxHeight: CGFloat = 2000
                        
                        if let height = result as? CGFloat, height > 0 {
                            let clampedHeight = min(max(height, minHeight), maxHeight)
                            print("HTMLView: Measured content height: \(height), clamped: \(clampedHeight)")
                            DispatchQueue.main.async {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    self.contentHeight?.wrappedValue = clampedHeight
                                }
                            }
                        } else if let heightInt = result as? Int, heightInt > 0 {
                            let clampedHeight = min(max(CGFloat(heightInt), minHeight), maxHeight)
                            print("HTMLView: Measured content height (Int): \(heightInt), clamped: \(clampedHeight)")
                            DispatchQueue.main.async {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    self.contentHeight?.wrappedValue = clampedHeight
                                }
                            }
                        } else {
                            print("HTMLView: Could not measure content height, using default of 600")
                            DispatchQueue.main.async {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    self.contentHeight?.wrappedValue = 600
                                }
                            }
                        }
                    }
                }
            }
            
            onWebViewLoaded?(true)
            onWebViewFailed?(false)
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("HTMLView: Navigation failed with error: \(error)")
            onWebViewFailed?(true)
            onWebViewLoaded?(false)
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("HTMLView: Provisional navigation failed with error: \(error)")
            onWebViewFailed?(true)
            onWebViewLoaded?(false)
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            print("HTMLView: Started loading content")
        }
    }
}

// MARK: - Preview
#Preview {
    let htmlString = """
    <!DOCTYPE html>
    <html>
    <head>
        <meta charset=\"UTF-8\">
        <title>Preview HTML</title>
    </head>
    <body>
        <div style=\"padding: 20px; background: white; border-radius: 8px;\">
            <h2 style=\"color: #007AFF;\">Test HTML Rendering</h2>
            <p>This is a test of HTML rendering in the shopping view.</p>
            <div class=\"product-card\">
                <h3 class=\"product-title\">Test Product</h3>
                <div class=\"product-price\">$99.99</div>
                <a href=\"#\" class=\"btn btn-primary\">Buy Now</a>
            </div>
        </div>
    </body>
    </html>
    """
    
    VStack(alignment: .leading, spacing: 16) {
        HTMLView(content: htmlString, onCreateNewTab: { url, title in
            print("Preview: Would create new tab with URL: \(url), title: \(title)")
        })
    }
    .frame(height: 400)
    .padding()
    .onAppear {
        print("HTMLView Preview: Rendering HTML string: \(htmlString)")
    }
} 
