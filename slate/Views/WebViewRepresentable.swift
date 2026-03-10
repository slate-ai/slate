//
//  WebViewRepresentable.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import Foundation
import SwiftUI
@preconcurrency import WebKit

// MARK: - Navigation Button
struct NavigationButton: View {
    let systemIconName: String
    let action: () -> Void
    let isEnabled: Bool

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemIconName)
                .imageScale(.medium)
                .frame(width: 28, height: 28)
                .background(isHovering && isEnabled ? Color.white : Color.clear)
                .cornerRadius(6)
                .foregroundColor(isEnabled ? Color("Primary") : Color("Secondary"))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
    }
}

// MARK: - Navigation Controls
struct NavigationControls: View {
    let webView: WKWebView?
    let canGoBack: Bool
    let canGoForward: Bool
    let currentURL: Binding<String>
    let isEditingURL: Binding<Bool>
    let onNavigate: () -> Void
    
    @StateObject private var siteSecurityManager = SiteSecurityManager.shared
    @State private var showSiteSettings = false
    
    var body: some View {
        HStack(spacing: 8) {
            NavigationButton(
                systemIconName: "chevron.left",
                action: { 
                    if let webView = webView {
                        webView.goBack() 
                    }
                },
                isEnabled: canGoBack && webView != nil
            )
            
            NavigationButton(
                systemIconName: "chevron.right",
                action: { 
                    if let webView = webView {
                        webView.goForward() 
                    }
                },
                isEnabled: canGoForward && webView != nil
            )
            
            NavigationButton(
                systemIconName: "arrow.clockwise",
                action: { 
                    if let webView = webView {
                        webView.reload() 
                    }
                },
                isEnabled: webView != nil
            )
            
            // URL Bar with integrated Site Settings Button
            HStack(spacing: 0) {
                // Site Settings Button integrated into URL bar
                SiteSettingsButton(
                    siteInfo: siteSecurityManager.currentSiteInfo,
                    webView: webView,
                    isPresented: $showSiteSettings
                )
                .padding(.leading, 0)
                .padding(.trailing, 4)
                
                TextField("Enter URL", text: currentURL)
                    .textFieldStyle(.plain)
                    .padding(.trailing, 8)
                    .frame(height: 28)
                    .onSubmit {
                        onNavigate()
                    }
                    .onChange(of: currentURL.wrappedValue) { oldValue, newValue in
                        // Defer state modification to avoid "Modifying state during view update"
                        DispatchQueue.main.async {
                            if !isEditingURL.wrappedValue {
                                isEditingURL.wrappedValue = true
                            }
                        }
                    }
            }
            .frame(height: 28)
            .background(.ultraThinMaterial)
            .cornerRadius(6)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }
}

// MARK: - Site Settings Button
struct SiteSettingsButton: View {
    let siteInfo: SiteSecurityInfo?
    let webView: WKWebView?
    @Binding var isPresented: Bool
    @State private var isHovering = false
    
    var body: some View {
        Button(action: { isPresented.toggle() }) {
            Image(systemName: "text.badge.star")
                .imageScale(.small)
                .frame(width: 28, height: 28)
                .background(isHovering ? Color.white : Color.clear)
                .cornerRadius(6)
                .foregroundColor(Color("Primary"))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Site settings")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            SiteSettingsPopover(
                siteInfo: siteInfo,
                webView: webView,
                isPresented: $isPresented
            )
        }
    }
}

struct WebViewWithNavigationControls: View {
    let tab: Tab
    let session: Session?
    let onCreateNewTab: ((String, String) -> Void)?
    let onWebViewReady: ((WKWebView?) -> Void)?
    
    @State private var currentURL: String = ""
    @State private var canGoBack: Bool = false
    @State private var canGoForward: Bool = false
    @State private var webView: WKWebView?
    @State private var isEditingURL: Bool = false
    
    init(tab: Tab, session: Session? = nil, onCreateNewTab: ((String, String) -> Void)? = nil, onWebViewReady: ((WKWebView?) -> Void)? = nil) {
        self.tab = tab
        self.session = session
        self.onCreateNewTab = onCreateNewTab
        self.onWebViewReady = onWebViewReady
        self._currentURL = State(initialValue: tab.url ?? "")
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Navigation Controls
            if !(tab.url == nil || tab.url?.isEmpty == true) {
                NavigationControls(
                    webView: webView,
                    canGoBack: canGoBack,
                    canGoForward: canGoForward,
                    currentURL: $currentURL,
                    isEditingURL: $isEditingURL,
                    onNavigate: {
                        navigateToURL()
                    }
                )
                .background(.regularMaterial)
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color.black.opacity(0.1)),
                    alignment: .bottom
                )
                .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
            }
            
            // WebView
            WebViewRepresentable(
                url: tab.url ?? "",
                tab: tab,
                session: session,
                currentURL: $currentURL,
                canGoBack: $canGoBack,
                canGoForward: $canGoForward,
                webView: $webView,
                isEditingURL: $isEditingURL,
                onCreateNewTab: onCreateNewTab
            )
            .onChange(of: webView) { oldValue, newValue in
                onWebViewReady?(newValue)
            }
            .onChange(of: tab.url) { oldValue, newValue in
                // Update currentURL when tab.url changes, but don't reload the webview
                // unless it's a significant change (like user typing in URL bar)
                // Defer state modification to avoid "Modifying state during view update"
                if let newURL = newValue, !newURL.isEmpty {
                    DispatchQueue.main.async {
                        currentURL = newURL
                    }
                }
            }
        }
    }
    
    private func navigateToURL() {
        guard !currentURL.isEmpty else { return }
        
        // Use SessionManager to process the URL bar input
        let processedURL = SessionManager.processURLBarInput(currentURL)
        
        if let url = URL(string: processedURL) {
            webView?.load(URLRequest(url: url))
            isEditingURL = false
            
            // Update tab URL
            tab.url = url.absoluteString
            
            // Update the currentURL to reflect the processed URL
            currentURL = url.absoluteString
        }
    }
}

struct WebViewRepresentable: NSViewRepresentable {
    let url: String
    let tab: Tab
    let session: Session?
    @Binding var currentURL: String
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var webView: WKWebView?
    @Binding var isEditingURL: Bool
    let onCreateNewTab: ((String, String) -> Void)?
    
    init(url: String, tab: Tab, session: Session? = nil, currentURL: Binding<String>, canGoBack: Binding<Bool>, canGoForward: Binding<Bool>, webView: Binding<WKWebView?>, isEditingURL: Binding<Bool>, onCreateNewTab: ((String, String) -> Void)? = nil) {
        self.url = url
        self.tab = tab
        self.session = session
        self._currentURL = currentURL
        self._canGoBack = canGoBack
        self._canGoForward = canGoForward
        self._webView = webView
        self._isEditingURL = isEditingURL
        self.onCreateNewTab = onCreateNewTab
    }
    
    func makeNSView(context: Context) -> WKWebView {
        // If a popup WebView was created for this URL, adopt it to preserve opener.
        // If URL changed in-flight (OAuth), fall back to the most recent popup.
        if let adopted = WebViewPopupBroker.shared.claim(for: url) ?? WebViewPopupBroker.shared.claimMostRecent() {
            if let custom = adopted as? CustomWebView {
                custom.onCreateNewTab = onCreateNewTab
            }
            adopted.navigationDelegate = context.coordinator
            adopted.uiDelegate = context.coordinator
            adopted.allowsBackForwardNavigationGestures = true
            adopted.allowsMagnification = true
            // Use system default UA to avoid sites misdetecting fullscreen support
            if #available(macOS 12.3, *) {
                adopted.configuration.preferences.isElementFullscreenEnabled = true
            } else {
                adopted.configuration.preferences.setValue(true, forKey: "fullScreenEnabled")
            }
            
            DispatchQueue.main.async {
                self.webView = adopted
            }
            
            context.coordinator.ensureObserversInstalled(on: adopted)
            WebViewCache.shared.set(webView: adopted, for: tab)
            return adopted
        }
        
        // Reuse cached webview if available; otherwise create and cache one per tab
        let configuration = WebKitEnvironment.shared.makeDefaultConfiguration()
        let webView = WebViewCache.shared.webView(for: tab, makeWith: CustomWebView(frame: .zero, configuration: configuration))
        if let custom = webView as? CustomWebView {
            custom.onCreateNewTab = onCreateNewTab
        }
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        // Use system default UA to avoid sites misdetecting fullscreen support
        if #available(macOS 12.3, *) {
            webView.configuration.preferences.isElementFullscreenEnabled = true
        } else {
            webView.configuration.preferences.setValue(true, forKey: "fullScreenEnabled")
        }
        
        // Ensure the webView binding is updated on the main queue
        DispatchQueue.main.async {
            self.webView = webView
        }
        
        // Only add observers once per webview instance
        context.coordinator.ensureObserversInstalled(on: webView)
        
        // If the webview has not loaded anything yet, load the initial URL
        if webView.url == nil, let initial = URL(string: url) {
            webView.load(URLRequest(url: initial))
        }
        
        return webView
    }
    
    func updateNSView(_ webView: WKWebView, context: Context) {
        // Update navigation state
        DispatchQueue.main.async {
            self.canGoBack = webView.canGoBack
            self.canGoForward = webView.canGoForward
        }
        
        // Only reload if the URL has actually changed and the webview is not already loading that URL
        // This prevents random refreshes caused by SwiftUI view updates
        if let currentWebViewURL = webView.url?.absoluteString,
           currentWebViewURL != url && !url.isEmpty {
            // Check if the webview is currently loading to avoid interrupting navigation
            if !webView.isLoading {
                if let targetURL = URL(string: url) {
                    webView.load(URLRequest(url: targetURL))
                }
            }
        }
    }
    
    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        // Do not tear down cached webviews when SwiftUI dismantles the NSView.
        // This preserves session state across tab switches.
        // Observers are kept for the lifetime of the webview.
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: WebViewRepresentable
        var hasNavigatedAway = false
        private var debugInstalledForWebViews = NSHashTable<WKWebView>.weakObjects()
        private var observersInstalledForWebViews = NSHashTable<WKWebView>.weakObjects()
        private let popupWindows = NSMapTable<WKWebView, PopupWindowController>(keyOptions: .weakMemory, valueOptions: .strongMemory)
        
        init(_ parent: WebViewRepresentable) {
            self.parent = parent
        }
        
        // MARK: - Debug Instrumentation
        func installDebugInstrumentation(on webView: WKWebView) {
            if debugInstalledForWebViews.contains(webView) {
                return
            }
            let userContent = webView.configuration.userContentController
            userContent.removeScriptMessageHandler(forName: "slateDebug")
            userContent.add(self, name: "slateDebug")
            
            let js = """
            (function(){
              const send = (type, data) => { try { window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.slateDebug && window.webkit.messageHandlers.slateDebug.postMessage({ type, data }); } catch(e) {}
              };
              try {
                const _origClose = window.close;
                window.close = function(){
                  try { send('dbg_close_called', { href: location.href, hasOpener: !!window.opener }); } catch(e) {}
                  try { return _origClose.apply(window, arguments); } catch(e) { /* ignore */ }
                };
              } catch(e) {}
            })();
            """
            let script = WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            userContent.addUserScript(script)
            debugInstalledForWebViews.add(webView)
        }
        
        // MARK: - Observer Management
        func ensureObserversInstalled(on webView: WKWebView) {
            if observersInstalledForWebViews.contains(webView) {
                return
            }
            webView.addObserver(self, forKeyPath: "title", options: [.new], context: nil)
            webView.addObserver(self, forKeyPath: "URL", options: [.new], context: nil)
            
            // Observe audio playback state (macOS 12+)
            if #available(macOS 12.0, *) {
                webView.addObserver(self, forKeyPath: "_isPlayingAudio", options: [.new, .initial], context: nil)
            }
            
            observersInstalledForWebViews.add(webView)
        }
        
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "slateDebug" {
                if let dict = message.body as? [String: Any], let type = dict["type"] as? String {
                    if type == "dbg_close_called" {
                        if let webView = message.webView as? WKWebView, let popupWindow = popupWindows.object(forKey: webView) {
                            popupWindow.close()
                            popupWindows.removeObject(forKey: webView)
                        }
                    }
                }
            }
        }
        
        // MARK: - Navigation Policy (Native CMD+Click Support)
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Check if CMD key was pressed during navigation
            if let event = NSApp.currentEvent, 
               event.modifierFlags.contains(.command),
               let url = navigationAction.request.url?.absoluteString,
               navigationAction.navigationType == .linkActivated {
                
                // CMD+Click detected on a link - open in new tab
                let title = navigationAction.request.url?.host ?? "New Tab"
                parent.onCreateNewTab?(url, title)
                decisionHandler(.cancel) // Prevent navigation in current tab
                return
            }
            
            // Allow normal navigation
            decisionHandler(.allow)
        }
        
        // MARK: - Download Support
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard let httpResponse = navigationResponse.response as? HTTPURLResponse,
                  let url = navigationResponse.response.url else {
                decisionHandler(.allow)
                return
            }
            
            let mimeType = httpResponse.mimeType ?? ""
            let contentDisposition = httpResponse.allHeaderFields["Content-Disposition"] as? String
            
            // Check if this should be downloaded instead of displayed
            let shouldDownload = shouldTriggerDownload(
                mimeType: mimeType,
                contentDisposition: contentDisposition,
                url: url
            )
            
            if shouldDownload {
                // Start download
                let filename = extractFilename(
                    from: contentDisposition,
                    url: url,
                    mimeType: mimeType
                )
                
                Task { @MainActor in
                    DownloadsManager.shared.startDownload(
                        url: url.absoluteString,
                        filename: filename,
                        session: parent.session
                    )
                }
                
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
        
        private func shouldTriggerDownload(mimeType: String, contentDisposition: String?, url: URL) -> Bool {
            // Check Content-Disposition header for attachment
            if let disposition = contentDisposition?.lowercased(),
               disposition.contains("attachment") {
                return true
            }
            
            // Check for common download MIME types
            let downloadMimeTypes = [
                "application/octet-stream",
                "application/zip",
                "application/x-zip-compressed",
                "application/pdf",
                "application/msword",
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                "application/vnd.ms-excel",
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "application/vnd.ms-powerpoint",
                "application/vnd.openxmlformats-officedocument.presentationml.presentation",
                "application/x-rar-compressed",
                "application/x-7z-compressed",
                "application/x-tar",
                "application/gzip",
                "application/x-dmg",
                "application/x-apple-diskimage",
                "application/vnd.apple.installer+xml"
            ]
            
            if downloadMimeTypes.contains(mimeType.lowercased()) {
                return true
            }
            
            // Check for common download file extensions
            let downloadExtensions = [
                "zip", "rar", "7z", "tar", "gz", "bz2",
                "exe", "msi", "dmg", "pkg",
                "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
                "mp3", "mp4", "avi", "mov", "mkv", "flv",
                "iso", "img", "deb", "rpm"
            ]
            
            let fileExtension = url.pathExtension.lowercased()
            if downloadExtensions.contains(fileExtension) {
                return true
            }
            
            return false
        }
        
        private func extractFilename(from contentDisposition: String?, url: URL, mimeType: String) -> String {
            // Try to extract filename from Content-Disposition header
            if let disposition = contentDisposition {
                // Look for filename= or filename*= in Content-Disposition
                let patterns = [
                    "filename\\*?=([\"']?)([^\"'\\r\\n]+)\\1",
                    "filename\\*?=UTF-8''([^\\r\\n]+)",
                    "filename\\*?=\"?([^\"\\r\\n]+)\"?"
                ]
                
                for pattern in patterns {
                    if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                       let match = regex.firstMatch(in: disposition, range: NSRange(disposition.startIndex..., in: disposition)) {
                        if let range = Range(match.range(at: 2), in: disposition) {
                            var filename = String(disposition[range])
                            // URL decode if needed
                            if let decoded = filename.removingPercentEncoding {
                                filename = decoded
                            }
                            return filename
                        }
                    }
                }
            }
            
            // Fallback to URL's last path component
            let urlFilename = url.lastPathComponent
            if !urlFilename.isEmpty && urlFilename != "/" {
                return urlFilename
            }
            
            // Generate filename based on MIME type
            let timestamp = DateFormatter.filename.string(from: Date())
            switch mimeType.lowercased() {
            case "application/pdf":
                return "document_\(timestamp).pdf"
            case "application/zip", "application/x-zip-compressed":
                return "archive_\(timestamp).zip"
            case "text/plain":
                return "document_\(timestamp).txt"
            case let mime where mime.hasPrefix("image/"):
                let ext = mime.components(separatedBy: "/").last ?? "jpg"
                return "image_\(timestamp).\(ext)"
            case let mime where mime.hasPrefix("video/"):
                let ext = mime.components(separatedBy: "/").last ?? "mp4"
                return "video_\(timestamp).\(ext)"
            case let mime where mime.hasPrefix("audio/"):
                let ext = mime.components(separatedBy: "/").last ?? "mp3"
                return "audio_\(timestamp).\(ext)"
            default:
                return "download_\(timestamp)"
            }
        }
        
        // MARK: - Custom Context Menu
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            let reqURL = navigationAction.request.url?.absoluteString ?? "nil"
            let _ = navigationAction.request.url?.host ?? ""
            
            // Create a real popup webview so window.open/opener semantics work
            if navigationAction.targetFrame == nil || navigationAction.targetFrame?.isMainFrame == false {
                // Distinguish between target=_blank (user link) vs window.open (script)
                if navigationAction.navigationType == .linkActivated {
                    // target=_blank → open in new tab, preserving opener by returning the created webview and registering it for adoption
                    WebKitEnvironment.shared.applySharedContext(to: configuration)
                    let newTabWebView = CustomWebView(frame: .zero, configuration: configuration)
                    newTabWebView.autoresizingMask = [.width, .height]
                    installDebugInstrumentation(on: newTabWebView)
                    newTabWebView.navigationDelegate = self
                    newTabWebView.uiDelegate = self
                    if let url = navigationAction.request.url?.absoluteString {
                        WebViewPopupBroker.shared.register(webView: newTabWebView, url: url)
                        let title = navigationAction.request.url?.host ?? "New Tab"
                        parent.onCreateNewTab?(url, title)
                    }
                    return newTabWebView
                } else {
                    // window.open → create native popup window with specs
                    WebKitEnvironment.shared.applySharedContext(to: configuration)
                    let popup = CustomWebView(frame: .zero, configuration: configuration)
                    popup.autoresizingMask = [.width, .height]
                    installDebugInstrumentation(on: popup)
                    
                    let popupWindow = PopupWindowController(webView: popup) { [weak self] in
                        self?.popupWindows.removeObject(forKey: popup)
                    }
                    self.popupWindows.setObject(popupWindow, forKey: popup)
                    popup.navigationDelegate = self
                    popup.uiDelegate = self
                    
                    // Apply window.open sizing and placement hints
                    let defaultSize = NSSize(width: 900, height: 700)
                    let width = windowFeatures.width?.doubleValue
                    let height = windowFeatures.height?.doubleValue
                    let size = (width != nil && height != nil) ? NSSize(width: width!, height: height!) : defaultSize
                    var origin: NSPoint? = nil
                    if let x = windowFeatures.x?.doubleValue, let y = windowFeatures.y?.doubleValue, let screen = NSScreen.main?.visibleFrame {
                        // Translate top-left based JS coords to AppKit bottom-left origin
                        origin = NSPoint(x: screen.minX + CGFloat(x), y: screen.maxY - CGFloat(y) - size.height)
                    }
                    let allowsResizing = windowFeatures.allowsResizing?.boolValue ?? true
                    popupWindow.applyWindowFeatures(size: size, origin: origin, allowsResizing: allowsResizing)
                    
                    popupWindow.show()
                    if let url = navigationAction.request.url?.absoluteString {
                        WebViewPopupBroker.shared.register(webView: popup, url: url)
                    }
                    return popup
                }
            }
            return nil
        }

        func webViewDidClose(_ webView: WKWebView) {
            print("[DBG] webViewDidClose for popup: \(String(describing: webView))")
            if let popupWindow = popupWindows.object(forKey: webView) {
                popupWindow.close()
                popupWindows.removeObject(forKey: webView)
            }
        }
        
        func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            // Handle file upload dialogs
            let openPanel = NSOpenPanel()
            openPanel.allowsMultipleSelection = parameters.allowsMultipleSelection
            openPanel.canChooseDirectories = parameters.allowsDirectories
            openPanel.canChooseFiles = parameters.allowsMultipleSelection || true
            
            openPanel.begin { result in
                if result == .OK {
                    completionHandler(openPanel.urls)
                } else {
                    completionHandler(nil)
                }
            }
        }
        
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = NSAlert()
            alert.messageText = "Alert"
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.runModal()
            completionHandler()
        }
        
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = NSAlert()
            alert.messageText = "Confirm"
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Cancel")
            let response = alert.runModal()
            completionHandler(response == .alertFirstButtonReturn)
        }
        
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
            let alert = NSAlert()
            alert.messageText = "Input Required"
            alert.informativeText = prompt
            
            let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
            textField.stringValue = defaultText ?? ""
            alert.accessoryView = textField
            
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Cancel")
            
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                completionHandler(textField.stringValue)
            } else {
                completionHandler(nil)
            }
        }
        
        // MARK: - Navigation Delegate Methods
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            installDebugInstrumentation(on: webView)
            DispatchQueue.main.async {
                // Update title
                if let title = webView.title {
                    self.parent.tab.title = title
                    
                    // Update session title if this is the first tab and it's a web tab
                    if let session = self.parent.session,
                       let firstTab = session.tabs.first,
                       firstTab.id == self.parent.tab.id {
                        session.updateTitleFromFirstTab()
                    }
                }
                
                // Update URL - but only update if this WebView belongs to this specific tab instance
                if let url = webView.url?.absoluteString {
                    // Update this WebView's internal currentURL for navigation controls
                    self.parent.currentURL = url
                    
                    // Only update tab URL if it's actually different to prevent unnecessary view updates
                    if self.parent.tab.url != url {
                        self.parent.tab.url = url
                    }
                    
                    // Track if user has navigated away from the initial URL
                    if url != self.parent.url {
                        self.hasNavigatedAway = true
                        print("🏁 Navigation finished: User navigated from \(self.parent.url) to \(url)")
                        print("📍 hasNavigatedAway set to: \(self.hasNavigatedAway)")
                    }
                }
                
                // Update site security info for the current URL
                SiteSecurityManager.shared.updateSiteInfo(for: webView.url)
                
                // Update navigation state for this WebView
                self.parent.canGoBack = webView.canGoBack
                self.parent.canGoForward = webView.canGoForward
                self.parent.isEditingURL = false
            }
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            installDebugInstrumentation(on: webView)
            // When navigating away, pause any media early to avoid audio overlap
            if hasNavigatedAway {
                WebKitEnvironment.shared.pauseAllMedia(in: webView)
            }
            // Update URL immediately when navigation starts - but only update shared currentURL if this is the active WebView
            if let url = webView.url?.absoluteString {
                DispatchQueue.main.async {
                    // Update this WebView's internal currentURL
                    self.parent.currentURL = url
                    
                    // Only update tab URL if it's actually different to prevent unnecessary view updates
                    if self.parent.tab.url != url {
                        self.parent.tab.url = url
                    }
                    
                    // Track if user has navigated away from the initial URL
                    if url != self.parent.url {
                        self.hasNavigatedAway = true
                        print("🚀 Navigation started: User navigated from \(self.parent.url) to \(url)")
                        print("📍 hasNavigatedAway set to: \(self.hasNavigatedAway)")
                    }
                }
            }
            
            // Update title if available
            if let title = webView.title, !title.isEmpty {
                DispatchQueue.main.async {
                    self.parent.tab.title = title
                }
            }
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("Navigation failed: \(error.localizedDescription)")
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("Provisional navigation failed: \(error.localizedDescription)")
        }
        
        func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            // Capture SSL certificate information for site security display
            if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
                if let serverTrust = challenge.protectionSpace.serverTrust {
                    // Update site security info with certificate details
                    DispatchQueue.main.async {
                        SiteSecurityManager.shared.updateSiteInfo(for: webView.url, serverTrust: serverTrust)
                    }
                }
                
                // Continue with default handling - accept the certificate
                let credential = URLCredential(trust: challenge.protectionSpace.serverTrust!)
                completionHandler(.useCredential, credential)
            } else {
                // Handle other authentication challenges with default behavior
                completionHandler(.performDefaultHandling, nil)
            }
        }
        
        override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
            if keyPath == "title" {
                if let webView = object as? WKWebView, let title = webView.title, !title.isEmpty {
                    DispatchQueue.main.async {
                        self.parent.tab.title = title
                        
                        // Update session title if this is the first tab and it's a web tab
                        if let session = self.parent.session,
                           let firstTab = session.tabs.first,
                           firstTab.id == self.parent.tab.id {
                            session.updateTitleFromFirstTab()
                        }
                    }
                }
            } else if keyPath == "URL" {
                if let webView = object as? WKWebView, let currentURL = webView.url?.absoluteString {
                    DispatchQueue.main.async {
                        // Update this WebView's internal currentURL
                        self.parent.currentURL = currentURL
                        
                        // Only update the tab's URL if it's actually different to prevent unnecessary view updates
                        // This prevents cross-tab contamination when WebViews navigate
                        if self.parent.tab.url != currentURL {
                            self.parent.tab.url = currentURL
                        }
                        
                        // Track if user has navigated away from the initial URL
                        // This is crucial for SPAs where navigation doesn't trigger delegate methods
                        if currentURL != self.parent.url {
                            self.hasNavigatedAway = true
                            print("🌐 URL Observer: User navigated from \(self.parent.url) to \(currentURL)")
                            print("📍 hasNavigatedAway set to: \(self.hasNavigatedAway)")
                        }
                    }
                }
            } else if keyPath == "_isPlayingAudio" {
                // Handle audio playback state changes
                if #available(macOS 12.0, *) {
                    if let webView = object as? WKWebView {
                        let isPlaying = webView.value(forKey: "_isPlayingAudio") as? Bool ?? false
                        DispatchQueue.main.async {
                            let tabUUID = self.parent.tab.ensureUUID()
                            if isPlaying {
                                AudioStateManager.shared.setPlaying(tabUUID: tabUUID)
                            } else {
                                AudioStateManager.shared.setStopped(tabUUID: tabUUID)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Custom WebView with Context Menu
class CustomWebView: WKWebView {
    var onCreateNewTab: ((String, String) -> Void)?
    
    deinit {
        print("[DBG] CustomWebView deinit: \(self)")
    }
    

    
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        
        // Get the clicked element info
        let point = convert(event.locationInWindow, from: nil)
        
        // Use JavaScript to get element info at the clicked point and selected text
        // Note: This is the most native approach possible - WebKit doesn't provide 
        // native APIs for DOM element inspection or text selection extraction
        let script = """
        (function() {
            const element = document.elementFromPoint(\(point.x), \(point.y));
            const selectedText = window.getSelection().toString().trim();
            
            // Check if clicked element is a link (including parent traversal)
            let linkElement = element;
            while (linkElement && linkElement.tagName !== 'A' && linkElement.parentElement) {
                linkElement = linkElement.parentElement;
            }
            
            if (linkElement && linkElement.tagName === 'A') {
                return JSON.stringify({
                    type: 'link', 
                    href: linkElement.href, 
                    text: linkElement.textContent?.trim() || linkElement.innerText?.trim() || linkElement.href,
                    selectedText: selectedText
                });
            } else if (selectedText) {
                return JSON.stringify({
                    type: 'text',
                    selectedText: selectedText
                });
            }
            return JSON.stringify({type: 'none'});
        })();
        """
        
        evaluateJavaScript(script) { result, error in
            DispatchQueue.main.async {
                if let jsonString = result as? String,
                   let data = jsonString.data(using: .utf8),
                   let elementInfo = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    
                    if elementInfo["type"] as? String == "link",
                       let href = elementInfo["href"] as? String,
                       let text = elementInfo["text"] as? String {
                        
                        // Find and replace the "Open Link" menu item with "Open in New Tab"
                        for (index, item) in menu.items.enumerated() {
                            if item.title == "Open Link" {
                                // Remove the existing "Open Link" item
                                menu.removeItem(at: index)
                                
                                // Create new "Open in New Tab" item
                                let openInNewTabItem = NSMenuItem(
                                    title: "Open in New Tab",
                                    action: #selector(self.openInNewTab(_:)),
                                    keyEquivalent: ""
                                )
                                openInNewTabItem.target = self
                                openInNewTabItem.representedObject = (href, text)
                                
                                // Insert at the same position
                                menu.insertItem(openInNewTabItem, at: index)
                                break
                            }
                        }
                    }
                    
                    // Add "Search with Google" option if there's selected text
                    if let selectedText = elementInfo["selectedText"] as? String, !selectedText.isEmpty {
                        // Remove any existing "Search with Google" items to avoid duplicates
                        menu.items.removeAll { $0.title.hasPrefix("Search with Google") }
                        
                        // Create "Search with Google" menu item with full text display
                        let searchItem = NSMenuItem(
                            title: "Search with Google",
                            action: #selector(self.searchWithGoogle(_:)),
                            keyEquivalent: ""
                        )
                        // Add tooltip to show the full selected text
                        searchItem.toolTip = "Search for: \(selectedText)"
                        searchItem.target = self
                        searchItem.representedObject = selectedText
                        
                        // Insert at the top of the menu for better visibility
                        menu.insertItem(searchItem, at: 0)
                    }
                }
            }
        }
    }
    
    @objc private func openInNewTab(_ sender: NSMenuItem) {
        if let (href, text) = sender.representedObject as? (String, String) {
            onCreateNewTab?(href, text)
        }
    }
    
    @objc private func searchWithGoogle(_ sender: NSMenuItem) {
        if let searchText = sender.representedObject as? String {
            // Create Google search URL
            let encodedText = searchText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? searchText
            let googleSearchURL = "https://www.google.com/search?q=\(encodedText)"
            
            // Open search in new tab
            onCreateNewTab?(googleSearchURL, "Google Search: \(searchText)")
        }
    }
}
