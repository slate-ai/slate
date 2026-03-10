//
//  WebViewPopupBroker.swift
//  slate
//
//  Bridges WKUIDelegate window.open() to our tab model by temporarily
//  holding created popup WKWebView instances until the UI creates a tab
//  for the target URL and can adopt the instance.
//

import Foundation
import WebKit

final class WebViewPopupBroker {
    static let shared = WebViewPopupBroker()
    
    private struct PendingWebView {
        let url: String
        let createdAt: Date
        weak var webView: WKWebView?
    }
    
    private var pending: [PendingWebView] = []
    private let queue = DispatchQueue(label: "slate.webkit.popupbroker", attributes: .concurrent)
    
    private init() {}
    
    func register(webView: WKWebView, url: String) {
        print("[DBG][Broker] Register popup webview=\(String(describing: webView)) for url=\(url)")
        let entry = PendingWebView(url: url, createdAt: Date(), webView: webView)
        queue.async(flags: .barrier) {
            // Clean up stale entries (> 60s) and nil webviews
            let now = Date()
            self.pending.removeAll { item in
                item.webView == nil || now.timeIntervalSince(item.createdAt) > 60
            }
            self.pending.append(entry)
        }
    }
    
    func claim(for url: String) -> WKWebView? {
        print("[DBG][Broker] Try claim for URL: \(url)")
        var claimed: WKWebView?
        queue.sync {
            if let index = self.pending.firstIndex(where: { $0.url == url && $0.webView != nil }) {
                claimed = self.pending[index].webView
            }
        }
        if let claimed = claimed {
            print("[DBG][Broker] Claimed by exact URL: \(String(describing: claimed))")
            queue.async(flags: .barrier) {
                self.pending.removeAll { $0.webView === claimed }
            }
            return claimed
        }
        return nil
    }

    func claimMostRecent() -> WKWebView? {
        print("[DBG][Broker] Try claim most recent")
        var claimed: WKWebView?
        queue.sync {
            claimed = self.pending.last { $0.webView != nil }?.webView
        }
        if let claimed = claimed {
            print("[DBG][Broker] Claimed most recent: \(String(describing: claimed))")
            queue.async(flags: .barrier) {
                self.pending.removeAll { $0.webView === claimed }
            }
            return claimed
        }
        print("[DBG][Broker] No pending popups to claim")
        return nil
    }
}


