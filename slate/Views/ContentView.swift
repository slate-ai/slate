//
//  ContentView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/9/25.
//

import SwiftUI
import SwiftData
import WebKit
import AppKit


struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Session> { session in
        session.isArchived == false
    }, sort: \Session.createdAt) private var allSessions: [Session]
    @Query(filter: #Predicate<Session> { session in
        session.isArchived == true
    }, sort: \Session.archivedAt, order: .reverse) private var archivedSessions: [Session]
    
    private var sessions: [Session] {
        allSessions.filter { !$0.isPinned }
    }
    
    private var pinnedSessions: [Session] {
        allSessions.filter { $0.isPinned }
    }
    @Query private var tabs: [Tab]
    @Binding var showNewTab: Bool
    @Binding var restoreLastSession: Bool
    @Binding var addNewTab: Bool
    @Binding var newSessionDefaultTabType: TabType
    @Binding var externalURL: URL?
    @State private var newSessionName = ""
    @State private var colorTheme: ColorTheme = .current
    @State private var selectedSession: Session? = nil
    @State private var selectedTab: Tab? = nil
    
    // Archived sessions state
    @State private var showArchivedSessions: Bool = false
    
    // Track last processed URL to prevent duplicates
    @State private var lastProcessedURL: String? = nil
    @State private var lastProcessedTime: Date? = nil
    
    var body: some View {
        ZStack {

            // Glass UI background
            Rectangle()
                .fill(.ultraThickMaterial)
                .ignoresSafeArea(.all, edges: .all)
            
            // Dynamic gradient background based on selected theme
            if colorTheme != .macDefault {
                LinearGradient(
                    gradient: Gradient(colors: colorTheme.gradientColors),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea(.all, edges: .all)
            }
            
            // Main content with glass effect
            HStack(spacing: 0) {
                SidebarView(
                    selectedSession: $selectedSession,
                    showArchivedSessions: $showArchivedSessions
                )
                .frame(width: 280)
                .padding(.top, 35)
                .padding(.leading, 0)
                DetailView
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .ignoresSafeArea(.all, edges: .all)
            .padding(.init(top: 0, leading: 0, bottom: 8, trailing: 8))
            .overlay(newSessionOverlay)
            .coordinateSpace(name: "contentView")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: { showNewTab = true }) {
                        Label("Add Session", systemImage: "plus")
                    }
                }
            }
        }
        .onAppear {
            // Initialize DownloadsManager with model context
            DownloadsManager.shared.setModelContext(modelContext)
            
            // Defer state modifications to avoid "Modifying state during view update"
            DispatchQueue.main.async {
                // Ensure we always have a session available
                ensureSessionAvailable()
                
                // Load the current color theme
                colorTheme = ColorTheme.current
            }
            
            // Listen for color theme changes
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("ColorThemeChanged"),
                object: nil,
                queue: .main
            ) { _ in
                withAnimation(.easeInOut(duration: 0.5)) {
                    colorTheme = ColorTheme.current
                }
            }
        }
        .onChange(of: restoreLastSession) { _, newValue in
            if newValue {
                restoreLastClosedSession()
                DispatchQueue.main.async { restoreLastSession = false }
            }
        }
        .onChange(of: allSessions) { _, _ in
            // Ensure we always have a session available when sessions change
            // Defer to avoid modifying state during view update
            DispatchQueue.main.async {
                ensureSessionAvailable()
            }
        }
        .onChange(of: selectedSession) { oldSession, newSession in
            // Handle session selection change - defer all state modifications
            DispatchQueue.main.async {
                guard let session = newSession else {
                    // If no session, select one
                    if let firstPinnedSession = pinnedSessions.first {
                        selectedSession = firstPinnedSession
                    } else if let firstSession = sessions.first {
                        selectedSession = firstSession
                    }
                    return
                }
                
                // Ensure the session has at least one tab
                if session.tabs.isEmpty {
                    addBlankTabToSession(session)
                }
                
                // Restore the last active tab for this session
                selectedTab = session.getLastActiveTab()
                
                // Defer save to avoid blocking the UI during session switch
                Task { @MainActor in
                    session.updateLastAccessed()
                    try? modelContext.save()
                }
            }
        }
        .onChange(of: externalURL) { _, newURL in
            if let url = newURL {
                let urlString = url.absoluteString
                
                // Check if this is a duplicate within the last 2 seconds
                if let lastURL = lastProcessedURL,
                   let lastTime = lastProcessedTime,
                   lastURL == urlString,
                   Date().timeIntervalSince(lastTime) < 2.0 {
                    print("[ContentView] Skipping duplicate URL: \(urlString)")
                    externalURL = nil
                    return
                }
                
                // Update tracking
                lastProcessedURL = urlString
                lastProcessedTime = Date()
                
                handleExternalURL(url)
                // Reset the external URL after handling
                externalURL = nil
            }
        }
    }

    private var DetailView: some View {
        Rectangle()
            .fill(Color.clear)
            .overlay(
                Group {
                    if let session = selectedSession {
                        SessionView(
                            session: session,
                            onTabSelected: { tab in
                                selectedTab = tab
                            },
                            addNewTab: $addNewTab
                        )
                        // Note: Removed .id(session.id) to avoid complete view recreation on session switch.
                        // The @Bindable session parameter handles updates properly.
                    } else {
                        Text("Select a session")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(.thinMaterial)
                            )
                            .padding(.top, 8)
                    }
                }
                .cornerRadius(12)
                .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
            )
            .ignoresSafeArea(.all, edges: .all)
    }

    private var newSessionOverlay: some View {
        Group {
            if showNewTab {
                ZStack {
//                    Color.black.opacity(0.2)
//                        .ignoresSafeArea()
//                        .onTapGesture {
//                            showNewTab = false
//                        }
                    Rectangle()
                        .fill(.thinMaterial.opacity(0.6))
                        .ignoresSafeArea()
                        .onTapGesture {
                            showNewTab = false
                        }
                    NewSessionView(
                        sessionQuery: $newSessionName,
                        onAdd: { tabType, query in
                            addSession(query: query, tabType: tabType)
                            showNewTab = false
                        },
                        isPresented: $showNewTab,
                        defaultTabType: newSessionDefaultTabType
                    )
                    .zIndex(3)
                }
            }
        }
    }
    

    
    

    private func addSession(query: String, tabType: TabType) {
        guard !query.isEmpty else { return }
        
        withAnimation {
            let newSession = SessionManager.createSession(
                query: query,
                tabType: tabType,
                sessionName: newSessionName,
                modelContext: modelContext
            )
            
            
            selectedSession = newSession
            showNewTab = false
            newSessionName = ""
        }
    }
    
    private func restoreLastClosedSession() {
        guard let lastArchivedSession = archivedSessions.first else {
            // No archived sessions to restore
            return
        }
        
        withAnimation {
            // Restore the session (unarchive it)
            lastArchivedSession.restore()
            
            // Save context
            try? modelContext.save()
            
            // Select the restored session
            selectedSession = lastArchivedSession
        }
    }
    
    /// Ensures there's always a session available, creating one if necessary
    private func ensureSessionAvailable() {
        if selectedSession == nil {
            // Try pinned sessions first, then regular sessions
            if let firstPinnedSession = pinnedSessions.first {
                selectedSession = firstPinnedSession
            } else if let firstSession = sessions.first {
                selectedSession = firstSession
            } else {
                // No sessions exist, create a blank one
                createBlankSession()
            }
        }
        
        // Also check if the selected session has no tabs and add one if needed
        if let session = selectedSession, session.tabs.isEmpty {
            addBlankTabToSession(session)
        }
    }
    
    /// Creates a new blank session with a blank tab
    private func createBlankSession() {
        withAnimation {
            let blankTab = Tab(
                url: nil,
                initialQuery: nil,
                title: "New Tab",
                timestamp: Date(),
                type: .web
            )
            
            let newSession = Session(
                name: "New Session",
                tabs: [blankTab],
                createdAt: Date(),
                lastAccessedAt: Date()
            )
            
            modelContext.insert(newSession)
            selectedSession = newSession
            
            // Save context
            try? modelContext.save()
        }
    }
    
    /// Adds a blank tab to an existing session
    private func addBlankTabToSession(_ session: Session) {
        let blankTab = Tab(
            url: nil,
            initialQuery: nil,
            title: "New Tab",
            timestamp: Date(),
            type: .web
        )
        
        session.tabs.append(blankTab)
        
        // Save context asynchronously to not block UI
        Task { @MainActor in
            try? modelContext.save()
        }
    }
    
    /// Handles external URLs from default browser behavior
    private func handleExternalURL(_ url: URL) {
        print("[ContentView] Handling external URL: \(url.absoluteString)")
        
        // Skip slate:// URLs as they're handled separately
        guard url.scheme == "http" || url.scheme == "https" else {
            print("[ContentView] Skipping non-http(s) URL: \(url.scheme ?? "nil")")
            return
        }
        
        // Create a new tab with the URL
        let urlTab = Tab(
            url: url.absoluteString,
            initialQuery: nil,
            title: url.host ?? "New Tab",
            timestamp: Date(),
            type: .web
        )
        
        // Create a new session with the tab
        let newSession = Session(
            name: url.host ?? "New Session",
            tabs: [urlTab],
            createdAt: Date(),
            lastAccessedAt: Date()
        )
        
        modelContext.insert(newSession)
        
        
        // Select the new session
        selectedSession = newSession
        
        // Save context
        try? modelContext.save()
        
        print("[ContentView] Created new session with URL: \(url.absoluteString)")
        
        // Activate window now that session is ready
        activateWindow()
    }
    
    /// Activates the app window - called after URL handling is complete
    private func activateWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let window = NSApplication.shared.windows.first {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            print("[ContentView] Activated window after URL handling")
        }
    }

}

#Preview {
    ContentView(showNewTab: .constant(false), restoreLastSession: .constant(false), addNewTab: .constant(false), newSessionDefaultTabType: .constant(.ask), externalURL: .constant(nil))
        .modelContainer(for: Tab.self, inMemory: true)
}
