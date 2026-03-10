//
//  TabView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/10/25.
//

import Foundation
import SwiftUI
import SwiftData
import WebKit



// MARK: - Tab View
struct TabView: View {
    let tab: Tab
    let session: Session?
    let isActive: Bool // Whether this tab is the currently active/selected tab
    @Binding var searchQuery: String
    @State private var isWebViewReady = false
    @State private var isTransitioningToWeb = false // Track when transitioning from blank to web
    @State private var webView: WKWebView? // Each tab manages its own webView reference
    @StateObject private var findManager = FindManager()
    @StateObject private var zoomManager = ZoomManager()
    @Environment(\.modelContext) private var modelContext
    let onTabCreated: ((Tab) -> Void)? // Callback for when a new tab is created
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    
    init(tab: Tab, session: Session? = nil, isActive: Bool = true, searchQuery: Binding<String>, onTabCreated: ((Tab) -> Void)? = nil, onInAppLinkTapped: ((URL) -> Void)? = nil) {
        self.tab = tab
        self.session = session
        self.isActive = isActive
        self._searchQuery = searchQuery
        self.onTabCreated = onTabCreated
        self.onInAppLinkTapped = onInAppLinkTapped
    }
    
    var body: some View {
        mainContent
            .overlay(findBarOverlay)
            .overlay(zoomBarOverlay)
            .onReceive(NotificationCenter.default.publisher(for: .showFindBar)) { _ in
                if isActive && tab.type == .web && webView != nil {
                    findManager.showFindBar()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .findNext)) { _ in
                if isActive && tab.type == .web && findManager.isVisible {
                    findManager.findNext()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .findPrevious)) { _ in
                if isActive && tab.type == .web && findManager.isVisible {
                    findManager.findPrevious()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .zoomIn)) { _ in
                if isActive && tab.type == .web && webView != nil {
                    zoomManager.zoomIn()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .zoomOut)) { _ in
                if isActive && tab.type == .web && webView != nil {
                    zoomManager.zoomOut()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .zoomReset)) { _ in
                if isActive && tab.type == .web && webView != nil {
                    zoomManager.resetZoom()
                }
            }
            .onKeyDown { event in
                // Handle Escape key to close find bar
                if event.keyCode == 53 { // Escape key
                    if findManager.isVisible {
                        findManager.hideFindBar()
                        return true
                    }
                }
                return false
            }
    }
    
    private var mainContent: some View {
        VStack(spacing: 0) {
            // Tab content
            if (tab.type == .web){
                // Show blank page for new tabs without URL or during transition, otherwise show web content
                if (tab.url == nil || tab.url?.isEmpty == true) || isTransitioningToWeb {
                    BlankTabView(
                        searchQuery: $searchQuery,
                        onSearch: { tabType, query in
                            handleNewTabQuery(tabType: tabType, query: query)
                        },
                        isNewTab: true
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    WebViewWithNavigationControls(
                        tab: tab,
                        session: session,
                        onCreateNewTab: { url, title in
                           createNewWebTab(url: url, title: title)
                        },
                        onWebViewReady: { webViewInstance in
                            webView = webViewInstance
                            isWebViewReady = webViewInstance != nil
                            findManager.setWebView(webViewInstance)
                            zoomManager.setWebView(webViewInstance)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onReceive(NotificationCenter.default.publisher(for: .refreshWebView)) { _ in
                        if isActive {
                            webView?.reload()
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .goBackWebView)) { _ in
                        if isActive {
                            webView?.goBack()
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .goForwardWebView)) { _ in
                        if isActive {
                            webView?.goForward()
                        }
                    }
                }
            } else if (tab.type == .html) {
                // Handle HTML content tabs
                if let htmlContent = tab.htmlContent {
                    HTMLView(
                        content: htmlContent, 
                        enableHeightAdjustment: false, 
                        onInAppLinkTapped: onInAppLinkTapped,
                        onCreateNewTab: { url, title in
                            createNewWebTab(url: url, title: title)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(0)
                } else {
                    Text("No HTML content available")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .foregroundColor(.secondary)
                }
            } else if (tab.type == .ask) {
                AIChatView(ai: tab.ai!, tab: tab, session: session!, onTabCreated: onTabCreated, onInAppLinkTapped: onInAppLinkTapped)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

            } else {
                if let ai = tab.ai {
                    AIChatView(ai: ai, tab: tab, session: session!, onTabCreated: onTabCreated, onInAppLinkTapped: onInAppLinkTapped)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // Fallback for other tab types
                    Text("Content for \(tab.type.displayName)")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    private var findBarOverlay: some View {
        Group {
            if tab.type == .web && findManager.isVisible {
                VStack {
                    HStack {
                        Spacer()
                        FindBar(
                            searchText: $findManager.searchText,
                            isVisible: $findManager.isVisible,
                            currentMatch: findManager.currentMatch,
                            totalMatches: findManager.totalMatches,
                            onFindNext: {
                                findManager.findNext()
                            },
                            onFindPrevious: {
                                findManager.findPrevious()
                            },
                            onClose: {
                                findManager.hideFindBar()
                            }
                        )
                        .frame(width: 350)
                        .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
                        .transition(.asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        ))
                    }
                    .padding(.top, 50)
                    .padding(.trailing, 30)
                    Spacer()
                }
                .onChange(of: findManager.searchText) { oldValue, newValue in
                    // Instant search with minimum 3 characters
                    if newValue.count >= 3 {
                        findManager.searchTextDidChange()
                    } else if newValue.isEmpty {
                        // Clear highlights when search is empty
                        findManager.clearSearch()
                    }
                }
            }
        }
    }
    
    private var zoomBarOverlay: some View {
        Group {
            if tab.type == .web && zoomManager.isVisible {
                VStack {
                    HStack {
                        Spacer()
                        ZoomBar(
                            isVisible: $zoomManager.isVisible,
                            zoomLevel: zoomManager.zoomLevel,
                            onZoomIn: {
                                zoomManager.zoomIn()
                            },
                            onZoomOut: {
                                zoomManager.zoomOut()
                            },
                            onZoomReset: {
                                zoomManager.resetZoom()
                            },
                            onClose: {
                                zoomManager.hideZoomBar()
                            }
                        )
                        .frame(width: 180)
                        .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
                        .transition(.asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        ))
                    }
                    .padding(.top, 50)
                    .padding(.trailing, 30)
                    Spacer()
                }
            }
        }
    }
    
    
    private func createNewWebTab(url: String, title: String) {
        guard let session = session else { return }
        
        print("TabView: Creating new web tab with URL: \(url), title: \(title)")
        
        withAnimation {
            let newTab = SessionManager.createTab(
                query: url,
                tabType: .web,
                modelContext: modelContext
            )
            
            // Find the current tab's position and insert the new tab right after it
            if let currentTabIndex = session.tabs.firstIndex(where: { $0.id == tab.id }) {
                // Set the new tab's sortIndex to be after the current tab
                newTab.sortIndex = tab.sortIndex + 1
                
                // Adjust sortIndex of all tabs that come after the current tab
                for existingTab in session.tabs {
                    if existingTab.sortIndex > tab.sortIndex {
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
            
            // Start background loading for the new tab
            if let urlString = newTab.url {
                WebViewCache.shared.startBackgroundLoading(for: newTab, url: urlString)
            }
            
            // Call the callback to notify parent views
            onTabCreated?(newTab)
        }
    }
    
    private func handleNewTabQuery(tabType: TabType, query: String) {
        guard let session = session else { return }
        
        withAnimation {
            // Use SessionManager to create a new tab with the proper configuration
            let newTab = SessionManager.createTab(
                query: query,
                tabType: tabType,
                modelContext: modelContext
            )
            
            // Update the current tab with the new tab's properties
            tab.url = newTab.url
            tab.title = newTab.title
            tab.type = newTab.type
            tab.initialQuery = newTab.initialQuery
            tab.ai = newTab.ai
            tab.htmlContent = newTab.htmlContent
            
            // Handle web-specific logic for URL loading and transitions
            if tab.type == .web, let urlString = tab.url, !urlString.isEmpty {
                // Set transition state to prevent blank view from disappearing too early
                isTransitioningToWeb = true
                
                // Force the web view to load the new URL
                if let url = URL(string: urlString) {
                    DispatchQueue.main.async {
                        webView?.load(URLRequest(url: url))
                        // Reset transition state after a short delay
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            isTransitioningToWeb = false
                        }
                    }
                }
                
                print("TabView: Updated tab to web with URL: \(urlString)")
            } else if tab.type == .ask {
                print("TabView: Updated tab to AI chat with query: \(query)")
            } else {
                print("TabView: Updated tab to type \(tabType) with query: \(query)")
            }
        }
    }
}

