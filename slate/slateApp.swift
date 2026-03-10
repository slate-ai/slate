//
//  slateApp.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/9/25.
//

import SwiftUI
import SwiftData
import AppKit

@main
struct slateApp: App {
    @State private var showNewTab = false
    @State private var autoArchiveManager: AutoArchiveManager?
    @State private var restoreLastSession = false
    @State private var addNewTab = false
    @State private var newSessionDefaultTabType: TabType = .ask
    @State private var updatesController = UpdatesController.shared
    @State private var showWelcomeScreen = AppConfig.shared.isFirstLaunch
    @State private var externalURL: URL? = nil
    @FocusedValue(\.blankTabContext) private var blankTabContext
    
    init() {
        // Disable automatic window tabbing to remove "Show Tab Bar" and "Show All Tabs" from View menu
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    
    // NSApplicationDelegate methods for window management
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    
    class AppDelegate: NSObject, NSApplicationDelegate {
        // Static reference to allow coordination with SwiftUI
        static var urlHandler: ((URL) -> Void)?
        // Store pending URLs that arrive before the handler is registered
        static var pendingURLs: [URL] = []
        // Track if we need to activate window after URL handling
        static var shouldActivateAfterURLHandling = false
        // Track processed URLs to prevent duplicates
        static var processedURLs: Set<String> = []
        
        func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
            if !flag {
                // If no visible windows, create one
                sender.windows.first?.makeKeyAndOrderFront(nil)
            }
            return true
        }
        
        func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
            return true
        }
        
        // Handle URLs when app is already running or launched with URL
        func application(_ application: NSApplication, open urls: [URL]) {
            print("[AppDelegate] Received \(urls.count) URL(s): \(urls.map { $0.absoluteString })")
            
            // Pass URLs to SwiftUI handler if it's registered, otherwise store them
            for url in urls {
                let urlString = url.absoluteString
                
                // Check if we've already processed this URL recently
                if AppDelegate.processedURLs.contains(urlString) {
                    print("[AppDelegate] Skipping duplicate URL: \(urlString)")
                    continue
                }
                
                // Mark as processed
                AppDelegate.processedURLs.insert(urlString)
                
                // Remove old URLs after 2 seconds to allow the same URL to be opened again later
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    AppDelegate.processedURLs.remove(urlString)
                }
                
                if let handler = AppDelegate.urlHandler {
                    print("[AppDelegate] Passing URL to handler: \(urlString)")
                    handler(url)
                } else {
                    print("[AppDelegate] Handler not ready, storing URL: \(urlString)")
                    AppDelegate.pendingURLs.append(url)
                    AppDelegate.shouldActivateAfterURLHandling = true
                }
            }
            
            // If app is already running with window, activate immediately
            if AppDelegate.urlHandler != nil, let window = application.windows.first {
                self.activateWindow(window, application: application)
            }
        }
        
        // Helper to activate window reliably
        private func activateWindow(_ window: NSWindow, application: NSApplication) {
            application.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            print("[AppDelegate] Activated window")
        }
        
        // Called when app finishes launching
        func applicationDidFinishLaunching(_ notification: Notification) {
            print("[AppDelegate] Application did finish launching")
            // Window activation will be handled by the callback after URL processing
        }
    }
    
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Session.self,
            Tab.self,
            AI.self,
            ChatMessage.self,
            Download.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            // If migration fails, try to create a fresh container
            print("Migration failed, attempting fresh container: \(error)")
            do {
                let freshConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, allowsSave: true)
                return try ModelContainer(for: schema, configurations: [freshConfiguration])
            } catch {
                fatalError("Could not create ModelContainer even with fresh attempt: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup(id: "main") {
            ZStack {
                if showWelcomeScreen {
                    WelcomeScreenView(isPresented: $showWelcomeScreen)
                        .onAppear {
                            // Mark as launched when welcome screen is shown
                            AppConfig.shared.markAsLaunched()
                            
                            // Set welcome screen window size
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                if let window = NSApplication.shared.windows.first {
                                    let welcomeSize = NSSize(width: 800, height: 800)
                                    window.setContentSize(welcomeSize)
                                    window.center()
                                }
                            }
                        }
                        .onChange(of: showWelcomeScreen) { _, newValue in
                            if !newValue {
                                // Welcome screen is being dismissed, maximize the window
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    if let window = NSApplication.shared.windows.first {
                                        window.zoom(nil)
                                    }
                                }
                            }
                        }
                } else {
                    ContentView(showNewTab: $showNewTab, restoreLastSession: $restoreLastSession, addNewTab: $addNewTab, newSessionDefaultTabType: $newSessionDefaultTabType, externalURL: $externalURL)
                        .onAppear {
                            // Maximize window when ContentView appears
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                if let window = NSApplication.shared.windows.first {
                                    window.zoom(nil)
                                }
                            }
                        }
                }
            }
            .preferredColorScheme(.light)  // Force light mode regardless of system setting
            .onAppear {
                print("[SlateApp] onAppear called - app starting up")
                
                // Register URL handler for AppDelegate with activation callback
                AppDelegate.urlHandler = { url in
                    print("[SlateApp] AppDelegate passing URL to SwiftUI: \(url.absoluteString)")
                    DispatchQueue.main.async {
                        externalURL = url
                    }
                }
                
                // Process any pending URLs that arrived before the handler was registered
                // Defer to avoid modifying state during view update
                if !AppDelegate.pendingURLs.isEmpty {
                    let pendingURLsCopy = AppDelegate.pendingURLs
                    AppDelegate.pendingURLs.removeAll()
                    DispatchQueue.main.async {
                        print("[SlateApp] Processing \(pendingURLsCopy.count) pending URL(s)")
                        // Process only unique URLs
                        let uniqueURLs = Array(Set(pendingURLsCopy.map { $0.absoluteString }))
                        for urlString in uniqueURLs {
                            if let url = URL(string: urlString) {
                                print("[SlateApp] Processing pending URL: \(urlString)")
                                externalURL = url
                            }
                        }
                    }
                }
                
                // Make window translucent
                if !showWelcomeScreen {
                    if let window = NSApplication.shared.windows.first {
                        window.isOpaque = false
                        window.backgroundColor = NSColor.clear
                        window.hasShadow = true
                        // Ensure the window can be resized and enter macOS fullscreen
                        window.styleMask.insert(.resizable)
                        window.collectionBehavior.insert(.fullScreenPrimary)
                        window.collectionBehavior.insert(.fullScreenAllowsTiling)
                        window.standardWindowButton(.zoomButton)?.isEnabled = true
                    }
                }
                
                // Initialize and start auto-archive manager
                if autoArchiveManager == nil {
                    autoArchiveManager = AutoArchiveManager(modelContext: sharedModelContainer.mainContext)
                    autoArchiveManager?.startAutoArchiving()
                }
                
                // Check for updates automatically on startup (with a small delay)
                print("[SlateApp] Scheduling update check in 2 seconds...")
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    print("[SlateApp] Triggering background update check now...")
                    updatesController.checkForUpdatesInBackground()
                }
            }
            .onDisappear {
                // Stop auto-archiving when app closes
                autoArchiveManager?.stopAutoArchiving()
            }
        }
        .modelContainer(sharedModelContainer)
        .windowStyle(.hiddenTitleBar)
        .handlesExternalEvents(matching: Set(arrayLiteral: "main"))
        .defaultSize(
            width: showWelcomeScreen ? 800 : 1200,
            height: showWelcomeScreen ? 800 : 800
        )
        // Allow window resizing and macOS fullscreen
        .windowResizability(showWelcomeScreen ? .contentSize : .automatic)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    updatesController.checkForUpdates()
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Session") {
                    // If in BlankTabView, switch tab type instead of opening NewSessionView
                    if let context = blankTabContext {
                        context.selectedTabType.wrappedValue = .ask
                    } else {
                        newSessionDefaultTabType = .ask
                        showNewTab = true
                    }
                }
                .keyboardShortcut("t", modifiers: [.command])
                
                Button("New Search Session") {
                    // If in BlankTabView, switch tab type instead of opening NewSessionView
                    if let context = blankTabContext {
                        context.selectedTabType.wrappedValue = .search
                    } else {
                        newSessionDefaultTabType = .search
                        showNewTab = true
                    }
                }
                .keyboardShortcut("s", modifiers: [.command])
                
                Button("New Tab") {
                    addNewTab = true
                }
                .keyboardShortcut("e", modifiers: [.command])
                
                Divider()
                
                Button("Restore Last Closed Session") {
                    restoreLastSession = true
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                
                
            }
            
            CommandGroup(after: .textEditing) {
                Divider()
                
                Button("Find...") {
                    NotificationCenter.default.post(name: .showFindBar, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command])
                
                Button("Find Next") {
                    NotificationCenter.default.post(name: .findNext, object: nil)
                }
                .keyboardShortcut("g", modifiers: [.command])
                
                Button("Find Previous") {
                    NotificationCenter.default.post(name: .findPrevious, object: nil)
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                
                Divider()
                
                Button("Refresh") {
                    NotificationCenter.default.post(name: .refreshWebView, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command])
                
                Button("Back") {
                    NotificationCenter.default.post(name: .goBackWebView, object: nil)
                }
                .keyboardShortcut("[", modifiers: [.command])
                
                Button("Forward") {
                    NotificationCenter.default.post(name: .goForwardWebView, object: nil)
                }
                .keyboardShortcut("]", modifiers: [.command])
                
                Divider()
            }
            
            // View menu - replace default to remove tab bar options
            CommandGroup(replacing: .sidebar) {
                Button("Zoom In") {
                    NotificationCenter.default.post(name: .zoomIn, object: nil)
                }
                .keyboardShortcut("+", modifiers: [.command])
                
                Button("Zoom Out") {
                    NotificationCenter.default.post(name: .zoomOut, object: nil)
                }
                .keyboardShortcut("-", modifiers: [.command])
                
                Button("Actual Size") {
                    NotificationCenter.default.post(name: .zoomReset, object: nil)
                }
                .keyboardShortcut("0", modifiers: [.command])

                Divider()
            }
        }
        
        Settings {
            SettingsView()
        }
    }
}
