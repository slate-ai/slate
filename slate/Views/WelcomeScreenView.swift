//
//  WelcomeScreenView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/9/25.
//

import SwiftUI

struct WelcomeScreenView: View {
    @Binding var isPresented: Bool
    @State private var animateGradient = false
    @State private var showContent = false
    @State private var currentStep = 1
    @State private var isDefaultBrowser = false
    @State private var showingDefaultBrowserAlert = false
    @State private var defaultBrowserStatus = "Not set as default browser"
    @State private var selectedColorTheme: ColorTheme = .current
    
    @ObservedObject private var updatesController = UpdatesController.shared
    
    var body: some View {
        ZStack {
            // Background gradient based on selected theme
            if selectedColorTheme != .macDefault {
                LinearGradient(
                    gradient: Gradient(colors: selectedColorTheme.gradientColors),
                    startPoint: animateGradient ? .topLeading : .bottomTrailing,
                    endPoint: animateGradient ? .bottomTrailing : .topLeading
                )
                .ignoresSafeArea(.all, edges: .all)
                .onAppear {
                    withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                        animateGradient.toggle()
                    }
                }
            } else {
                // Mac Default theme - just the material background
                Rectangle()
                    .fill(.ultraThickMaterial)
                    .ignoresSafeArea(.all, edges: .all)
            }
            
            VStack(spacing: 0) {
                // Progress indicator
//                HStack {
//                    ForEach(1...3, id: \.self) { step in
//                        Circle()
//                            .fill(step <= currentStep ? Color("Primary") : Color.gray.opacity(0.3))
//                            .frame(width: 12, height: 12)
//                        
//                        if step < 3 {
//                            Rectangle()
//                                .fill(step < currentStep ? Color("Primary") : Color.gray.opacity(0.3))
//                                .frame(height: 2)
//                                .frame(maxWidth: .infinity)
//                        }
//                    }
//                }
//                .padding(.horizontal, 40)
//                .padding(.top, 20)
                
                // Step content
                Group {
                    switch currentStep {
                    case 1:
                        welcomeStep
                    case 2:
                        generalSettingsStep
                    case 3:
                        shortcutsStep
                    default:
                        welcomeStep
                    }
                }
                .animation(.easeInOut(duration: 0.3), value: currentStep)
                
                // Navigation buttons
                HStack {
                    if currentStep > 1 {
                        Button("Back") {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                currentStep -= 1
                            }
                        }
                        .buttonStyle(WelcomeButtonStyle(isPrimary: false))
                    }
                    
                    Spacer()
                    
                    Button(currentStep == 3 ? "Get Started" : "Next") {
                        if currentStep < 3 {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                currentStep += 1
                            }
                        } else {
                            // Final step - complete setup
                            completeSetup()
                        }
                    }
                    .buttonStyle(WelcomeButtonStyle(isPrimary: true))
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 20)
            }
        }
        .toolbar(.hidden, for: .windowToolbar)
        .onAppear {
            withAnimation {
                showContent = true
            }
            loadSettings()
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
    
    // MARK: - Step Views
    
    private var welcomeStep: some View {
        VStack(spacing: 40) {
            Spacer()
            
            // App icon and title
            VStack(spacing: 24) {
                // App icon
                Image("slate-logo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 120, height: 120)
                    .scaleEffect(showContent ? 1.0 : 0.5)
                    .opacity(showContent ? 1.0 : 0.0)
                    .animation(.spring(response: 0.8, dampingFraction: 0.6).delay(0.2), value: showContent)
                
                // App name
                Text("Welcome to Slate")
                    .font(.custom("PT Sans", size: 36))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                    .scaleEffect(showContent ? 1.0 : 0.8)
                    .opacity(showContent ? 1.0 : 0.0)
                    .animation(.spring(response: 0.8, dampingFraction: 0.6).delay(0.4), value: showContent)
                
                // Tagline
                Text("AI-first Browser")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(.indigo.opacity(0.75))
                    //.shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                    .multilineTextAlignment(.center)
                    .scaleEffect(showContent ? 1.0 : 0.8)
                    .opacity(showContent ? 1.0 : 0.0)
                    .animation(.spring(response: 0.8, dampingFraction: 0.6).delay(0.6), value: showContent)
            }
            
            // Features list
            VStack(spacing: 16) {
                FeatureRow(icon: "brain.head.profile", title: "AI-Powered Browsing", description: "Search, get answers and navigate the web with your AI assistant")
                FeatureRow(icon: "square.stack.3d.up", title: "Session Management", description: "Browser designed around your AI chat sessions")
                FeatureRow(icon: "arrow.clockwise", title: "Auto-Archive", description: "Keep your workspace clean automatically")
            }
            .scaleEffect(showContent ? 1.0 : 0.8)
            .opacity(showContent ? 1.0 : 0.0)
            .animation(.spring(response: 0.8, dampingFraction: 0.6).delay(0.8), value: showContent)
            
            Spacer()
        }
        .padding(.horizontal, 40)
    }
    
    private var generalSettingsStep: some View {
        VStack(spacing: 40) {
            Spacer()
            
            // Header
            VStack(spacing: 16) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 48))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                
                Text("Configure Settings")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                
                Text("Let's set up Slate to work best for you")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
            }
            
            // Settings
            VStack(spacing: 24) {
                // Color Theme setting
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Color Theme")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.secondary)
                        Text("Choose your preferred color scheme")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    // Color theme selector with circles
                    HStack(spacing: 12) {
                        ForEach(ColorTheme.allCases) { theme in
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    selectedColorTheme = theme
                                }
                            }) {
                                ZStack {
                                    // Color circle
                                    Circle()
                                        .fill(theme.previewColor)
                                        .frame(width: 32, height: 32)
                                    
                                    // Selection ring
                                    if selectedColorTheme == theme {
                                        Circle()
                                            .stroke(Color.white, lineWidth: 2)
                                            .frame(width: 40, height: 40)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .help(theme.rawValue)
                        }
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.thinMaterial)
                )
                
                // Auto-update setting
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Auto Updates")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.secondary)
                        Text("Automatically download and install updates")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Toggle("", isOn: $updatesController.isAutoUpdateEnabled)
                        .toggleStyle(.switch)
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.thinMaterial)
                )
                
                
                // Default browser setting
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Default Browser")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.secondary)
                            Text(defaultBrowserStatus)
                                .font(.system(size: 14))
                                .foregroundColor(isDefaultBrowser ? .green : .secondary)
                        }
                        
                        Spacer()
                    }
                    
                    if !isDefaultBrowser {
                        Button("Make Slate Default Browser") {
                            setAsDefaultBrowser()
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.thinMaterial)
                )
            }
            
            Spacer()
        }
        .padding(.horizontal, 40)
    }
    
    private var shortcutsStep: some View {
        VStack(spacing: 40) {
            Spacer()
            
            // Header
            VStack(spacing: 16) {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 48))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                
                Text("Keyboard Shortcuts")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                
                Text("Learn the essential shortcuts to get the most out of Slate")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            // Shortcuts preview
            VStack(spacing: 16) {
                ShortcutPreviewRow(shortcut: "⌘T", description: "New Session")
                ShortcutPreviewRow(shortcut: "⌘S", description: "New Search Session")
                ShortcutPreviewRow(shortcut: "⌘E", description: "New Tab")
                ShortcutPreviewRow(shortcut: "⌘F", description: "Find in Page")
                ShortcutPreviewRow(shortcut: "⌘R", description: "Refresh Webpage")
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.thinMaterial)
            )
            
            Text("You can view all shortcuts anytime in Settings")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            
            Spacer()
        }
        .padding(.horizontal, 40)
    }
    
    // MARK: - Helper Methods
    
    private func completeSetup() {
        // Save all settings
        
        // Save color theme
        selectedColorTheme.save()
        
        // Post notification to update the main UI
        NotificationCenter.default.post(
            name: NSNotification.Name("ColorThemeChanged"),
            object: nil
        )
        
        
        // Close welcome screen
        withAnimation(.easeInOut(duration: 0.5)) {
            isPresented = false
        }
    }
    
    private func loadSettings() {
        selectedColorTheme = ColorTheme.current
        checkDefaultBrowserStatus()
    }
    
    private func checkDefaultBrowserStatus() {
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
        
        let httpResult = LSSetDefaultHandlerForURLScheme("http" as CFString, bundleIdentifier as CFString)
        let httpsResult = LSSetDefaultHandlerForURLScheme("https" as CFString, bundleIdentifier as CFString)
        
        if httpResult == noErr && httpsResult == noErr {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                checkDefaultBrowserStatus()
            }
        } else {
            showingDefaultBrowserAlert = true
        }
    }
    
    private func openDefaultBrowserSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.general") {
            NSWorkspace.shared.open(url)
        }
    }
    
}

struct FeatureRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.secondary)
                    .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 0)
                
                Text(description)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.thinMaterial)
        )
    }
}

struct ShortcutPreviewRow: View {
    let shortcut: String
    let description: String
    
    var body: some View {
        HStack {
            Text(description)
                .font(.system(size: 14))
            
            Spacer()
            
            // Keyboard shortcut display
            HStack(spacing: 4) {
                ForEach(shortcut.components(separatedBy: ""), id: \.self) { component in
                    if !component.isEmpty {
                        Text(component)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(NSColor.controlBackgroundColor))
                                    .stroke(Color(NSColor.separatorColor), lineWidth: 1)
                            )
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

struct WelcomeButtonStyle: ButtonStyle {
    let isPrimary: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .semibold, design: .rounded))
            .foregroundColor(isPrimary ? .white : Color("Primary"))
            .padding(.horizontal, 32)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isPrimary ? Color("PrimaryButton") : Color.white)
                    .shadow(
                        color: isPrimary ? Color("Primary").opacity(0.3) : Color.black.opacity(0.1),
                        radius: 4,
                        x: 2,
                        y: 2
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

#Preview {
    WelcomeScreenView(isPresented: .constant(true))
}
