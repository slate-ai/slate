//
//  WebKitEnvironment.swift
//  slate
//
//  Provides a shared WebKit context (process pool and data store)
//  so cookies, storage, and session state are shared across all tabs.
//

import Foundation
import WebKit
import ObjectiveC

final class WebKitEnvironment {
    static let shared = WebKitEnvironment()
    // Global policy: handle window.open/target=_blank in same tab by default
    // This mirrors many in-app browsers and avoids opener/postMessage brittleness
    static var openPopupsInSameTab: Bool = true
    
    let processPool: WKProcessPool
    let dataStore: WKWebsiteDataStore
    
    // Safari user agent string for better website compatibility
    private let safariUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.1 Safari/605.1.15"
    
    private init() {
        self.processPool = WKProcessPool()
        self.dataStore = WKWebsiteDataStore.default()
    }
    
    func applySharedContext(to configuration: WKWebViewConfiguration) {
        configuration.processPool = processPool
        configuration.websiteDataStore = dataStore
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")

        // Set Safari user agent to improve website compatibility
        configuration.applicationNameForUserAgent = safariUserAgent

        // Enable media playback and fullscreen capabilities for sites like YouTube/Slides
        configuration.allowsAirPlayForMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        if #available(macOS 12.3, *) {
            configuration.preferences.isElementFullscreenEnabled = true
        }

        // Best-effort toggles using ObjC runtime so we don't depend on SDK availability
        if configuration.responds(to: Selector(("setAllowsInlineMediaPlayback:"))) {
            configuration.setValue(true, forKey: "allowsInlineMediaPlayback")
        }
        if configuration.responds(to: Selector(("setAllowsPictureInPictureMediaPlayback:"))) {
            configuration.setValue(true, forKey: "allowsPictureInPictureMediaPlayback")
        }
        if configuration.preferences.responds(to: Selector(("setFullScreenEnabled:"))) {
            configuration.preferences.setValue(true, forKey: "fullScreenEnabled")
        }
        
        // Apply content blocking rules (ad blocking and tracking protection)
        // Must be called synchronously to ensure rules are applied before WebView is created
        ContentBlockerManager.shared.applyRules(to: configuration)
    }
    
    func makeDefaultConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        applySharedContext(to: configuration)
        return configuration
    }
    
    /// Creates a configuration for background tabs that requires user action for media playback
    /// This prevents audio/video from auto-playing in tabs that haven't been viewed yet
    func makeBackgroundConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        applySharedContext(to: configuration)
        
        // Override: Require user action for media playback in background tabs
        // This prevents YouTube and other sites from auto-playing audio
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        
        return configuration
    }
}


// MARK: - Per-Tab WebView Cache
/// Stores a single WKWebView instance per Tab so switching away and back retains state.
/// Weakly keys by Tab object identity to avoid memory leaks when tabs are closed.
final class WebViewCache {
    static let shared = WebViewCache()
    private let map = NSMapTable<AnyObject, WKWebView>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    private init() {}

    /// Returns an existing WKWebView for a tab without creating a new one.
    func existingWebView(for tab: Tab) -> WKWebView? {
        return map.object(forKey: tab)
    }

    func webView(for tab: Tab, makeWith configuration: @autoclosure () -> WKWebView) -> WKWebView {
        if let existing = map.object(forKey: tab) {
            // Ensure fullscreen is enabled; if not, recreate the webview so preferences take effect
            var isFullScreenOK = false
            if #available(macOS 12.3, *) {
                isFullScreenOK = existing.configuration.preferences.isElementFullscreenEnabled
            } else {
                if let enabled = existing.configuration.preferences.value(forKey: "fullScreenEnabled") as? Bool {
                    isFullScreenOK = enabled
                }
            }
            if isFullScreenOK {
                return existing
            }
        }
        let created = configuration()
        map.setObject(created, forKey: tab)
        return created
    }

    func set(webView: WKWebView, for tab: Tab) {
        map.setObject(webView, forKey: tab)
    }

    func remove(for tab: Tab) {
        map.removeObject(forKey: tab)
    }
    
    /// Creates a WebView for a background tab and starts loading the URL immediately
    /// This enables background loading for tabs that aren't currently visible
    func startBackgroundLoading(for tab: Tab, url: String) {
        // Only start background loading for web tabs that have a URL
        guard tab.type == .web, !url.isEmpty, let targetURL = URL(string: url) else {
            return
        }
        
        // Check if WebView already exists
        if existingWebView(for: tab) != nil {
            return // Already exists, no need to create another
        }
        
        // Create WebView with configuration that requires user action for media playback
        // This prevents audio/video from auto-playing in background tabs
        let configuration = WebKitEnvironment.shared.makeBackgroundConfiguration()
        let webView = CustomWebView(frame: .zero, configuration: configuration)
        
        // Configure WebView
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        
        // Enable fullscreen support
        if #available(macOS 12.3, *) {
            webView.configuration.preferences.isElementFullscreenEnabled = true
        } else {
            webView.configuration.preferences.setValue(true, forKey: "fullScreenEnabled")
        }
        
        // Set up navigation delegate for title updates
        let delegate = BackgroundWebViewDelegate(tab: tab)
        webView.navigationDelegate = delegate
        delegate.setupTitleObserver(for: webView)
        
        // Store delegate reference in the webView to prevent deallocation
        // Using objc_setAssociatedObject to associate the delegate with the webView
        objc_setAssociatedObject(webView, "BackgroundDelegate", delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        
        // Cache the WebView
        set(webView: webView, for: tab)
        
        // Start loading the URL in background
        webView.load(URLRequest(url: targetURL))
        
        print("WebViewCache: Started background loading for tab: \(tab.title) -> \(url)")
    }
}

// MARK: - Background WebView Navigation Delegate
/// A simple navigation delegate for background WebViews that updates tab titles
class BackgroundWebViewDelegate: NSObject, WKNavigationDelegate {
    weak var tab: Tab?
    private var titleObserver: NSKeyValueObservation?
    
    init(tab: Tab) {
        self.tab = tab
        super.init()
    }
    
    func setupTitleObserver(for webView: WKWebView) {
        // Observe title changes via KVO
        titleObserver = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                if let title = webView.title, !title.isEmpty, let tab = self?.tab {
                    tab.title = title
                    print("BackgroundWebViewDelegate: Updated tab title to: \(title)")
                }
            }
        }
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.async { [weak self] in
            // Update title when navigation finishes
            if let title = webView.title, !title.isEmpty, let tab = self?.tab {
                tab.title = title
                print("BackgroundWebViewDelegate: Navigation finished, updated tab title to: \(title)")
            }
            
            // Update URL
            if let url = webView.url?.absoluteString, let tab = self?.tab {
                tab.url = url
            }
        }
    }
    
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        DispatchQueue.main.async { [weak self] in
            // Update title if available during navigation start
            if let title = webView.title, !title.isEmpty, let tab = self?.tab {
                tab.title = title
            }
            
            // Update URL
            if let url = webView.url?.absoluteString, let tab = self?.tab {
                tab.url = url
            }
        }
    }
    
    deinit {
        titleObserver?.invalidate()
    }
}


// MARK: - WebView Lifecycle Helpers
extension WebKitEnvironment {
    /// Best-effort: pause and mute all media elements in the page.
    func muteAllMedia(in webView: WKWebView, muted: Bool = true) {
        let muteValue = muted ? "true" : "false"
        let js = """
        (function(){
          try {
            var els = Array.from(document.querySelectorAll('video,audio'));
            els.forEach(function(el){
              try { el.muted = \(muteValue); } catch(e){}
            });
            return els.length || 0;
          } catch(e) { return -1; }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Best-effort: pause all media and prevent autoplay.
    func pauseAllMedia(in webView: WKWebView) {
        let js = """
        (function(){
          try {
            var els = Array.from(document.querySelectorAll('video,audio'));
            els.forEach(function(el){
              try { el.pause && el.pause(); } catch(e){}
              try { el.autoplay = false; } catch(e){}
              try { el.muted = true; } catch(e){}
            });
            return els.length || 0;
          } catch(e) { return -1; }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Stop loading, clear delegates, and try to detach content to allow deallocation.
    func stopAndTearDown(webView: WKWebView) {
        // Stop any in-flight navigation
        webView.stopLoading()
        // Try to pause/mute any remaining media
        pauseAllMedia(in: webView)
        // Clear delegates to break retain cycles
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        // Load a blank page to unload heavy sites
        webView.loadHTMLString("", baseURL: nil)
        // Detach from view hierarchy if attached
        webView.removeFromSuperview()
    }
}


