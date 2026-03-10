//
//  GeneralSettingsView.swift
//  slate
//
//  Created by Assistant on 9/23/25.
//

import SwiftUI
import AppKit

struct GeneralSettingsView: View {
    @State private var isDefaultBrowser = false
    @State private var showingDefaultBrowserAlert = false
    @State private var defaultBrowserStatus = "Not set as default browser"
    @State private var selectedColorTheme: ColorTheme = .current
    
    @ObservedObject private var updatesController = UpdatesController.shared
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                
                // Color Theme Section
                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "paintpalette")
                                .font(.title2)
                                .foregroundColor(.accentColor)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Appearance")
                                    .font(.headline)
                                Text("Choose your color theme")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                        }
                        
                        // Color theme selector with circles
                        HStack(spacing: 16) {
                            ForEach(ColorTheme.allCases) { theme in
                                Button(action: {
                                    selectedColorTheme = theme
                                    theme.save()
                                    
                                    // Post notification to update the UI
                                    NotificationCenter.default.post(
                                        name: NSNotification.Name("ColorThemeChanged"),
                                        object: nil
                                    )
                                    
                                }) {
                                    ZStack {
                                        // Color circle
                                        Circle()
                                            .fill(theme.previewColor)
                                            .frame(width: 40, height: 40)
                                        
                                        // Selection ring
                                        if selectedColorTheme == theme {
                                            Circle()
                                                .stroke(Color.accentColor, lineWidth: 2)
                                                .frame(width: 48, height: 48)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .help(theme.rawValue)
                            }
                        }
                        .padding(.top, 8)
                    }
                    .padding()
                }
                
                // Updates Section
                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "arrow.clockwise.circle")
                                .font(.title2)
                                .foregroundColor(.accentColor)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Updates")
                                    .font(.headline)
                            }
                            
                            Spacer()
                        }
                        
                        Toggle("Automatically update Slate", isOn: $updatesController.isAutoUpdateEnabled)
                            .toggleStyle(.checkbox)
                        
                        HStack {
                            Button("Check for Updates Now") {
                                updatesController.checkForUpdates()
                            }
                            .buttonStyle(.bordered)
                            
                            Spacer()
                        }
                    }
                    .padding()
                }
                
                // Default Browser Section
                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "globe")
                                .font(.title2)
                                .foregroundColor(.accentColor)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Default Browser")
                                    .font(.headline)
                            }
                            
                            Spacer()
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(defaultBrowserStatus)
                                    .font(.subheadline)
                                    .foregroundColor(isDefaultBrowser ? .green : .secondary)
                                
                                Spacer()
                            }
                            
                            Button(isDefaultBrowser ? "Slate is your default browser" : "Make Slate Default Browser") {
                                if !isDefaultBrowser {
                                    setAsDefaultBrowser()
                                }
                            }
                            .buttonStyle(.bordered)
                            .disabled(isDefaultBrowser)
                        }
                    }
                    .padding()
                }
                
                
                Spacer()
            }
            .padding()
        }
        .onAppear {
            checkDefaultBrowserStatus()
            loadSettings()
        }
        .onChange(of: updatesController.isAutoUpdateEnabled) { newValue in
        }
        .alert("Default Browser", isPresented: $showingDefaultBrowserAlert) {
            Button("Open System Preferences") {
                openDefaultBrowserSettings()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("To set Slate as your default browser, please go to System Preferences > General > Default web browser and select Slate.")
        }
    }
    
    // MARK: - Default Browser Functionality
    
    private func checkDefaultBrowserStatus() {
        // Check if Slate is set as default browser
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.slate.app"
        
        if let defaultBrowser = LSCopyDefaultHandlerForURLScheme("http" as CFString)?.takeRetainedValue() as String? {
            isDefaultBrowser = defaultBrowser == bundleIdentifier
            defaultBrowserStatus = isDefaultBrowser ? "Slate is your default browser" : "Not set as default browser"
        } else {
            isDefaultBrowser = false
            defaultBrowserStatus = "Unable to determine default browser"
        }
    }
    
    private func setAsDefaultBrowser() {
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.slate.app"
        
        // Attempt to set as default browser
        let httpResult = LSSetDefaultHandlerForURLScheme("http" as CFString, bundleIdentifier as CFString)
        let httpsResult = LSSetDefaultHandlerForURLScheme("https" as CFString, bundleIdentifier as CFString)
        
        if httpResult == noErr && httpsResult == noErr {
            // Successfully set as default
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                checkDefaultBrowserStatus()
            }
        } else {
            // Show alert to guide user to System Preferences
            showingDefaultBrowserAlert = true
        }
    }
    
    private func openDefaultBrowserSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.general") {
            NSWorkspace.shared.open(url)
        }
    }
    
    // MARK: - Settings Persistence
    
    private func loadSettings() {
        // Auto-update setting is now handled by UpdatesController directly
        
        
        // Load color theme setting
        selectedColorTheme = ColorTheme.current
    }
    
}

#Preview {
    GeneralSettingsView()
        .frame(width: 500, height: 600)
}
