//
//  ShortcutsSettingsView.swift
//  slate
//
//  Created by Assistant on 9/23/25.
//

import SwiftUI

struct ShortcutsSettingsView: View {
    let shortcuts: [ShortcutCategory] = [
        ShortcutCategory(
            name: "Sessions & Tabs",
            shortcuts: [
                KeyboardShortcut(key: "⌘T", description: "New Session"),
                KeyboardShortcut(key: "⌘S", description: "New Search Session"),
                KeyboardShortcut(key: "⌘E", description: "New Tab"),
                KeyboardShortcut(key: "⇧⌘T", description: "Restore Last Closed Session"),
                KeyboardShortcut(key: "⇧⌘E", description: "Restore Tab")
            ]
        ),
        ShortcutCategory(
            name: "Navigation",
            shortcuts: [
                KeyboardShortcut(key: "⌘[", description: "Navigate Back"),
                KeyboardShortcut(key: "⌘]", description: "Navigate Forward"),
                KeyboardShortcut(key: "⌘R", description: "Refresh Webpage")
            ]
        ),
        ShortcutCategory(
            name: "Search & Find",
            shortcuts: [
                KeyboardShortcut(key: "⌘F", description: "Find in Page"),
                KeyboardShortcut(key: "⌘G", description: "Find Next"),
                KeyboardShortcut(key: "⇧⌘G", description: "Find Previous")
            ]
        ),
        ShortcutCategory(
            name: "View",
            shortcuts: [
                KeyboardShortcut(key: "⌘+", description: "Zoom In"),
                KeyboardShortcut(key: "⌘-", description: "Zoom Out"),
                KeyboardShortcut(key: "⌘0", description: "Actual Size")
            ]
        )
    ]
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                
                // Shortcuts by category
                ForEach(shortcuts, id: \.name) { category in
                    VStack(alignment: .leading, spacing: 16) {
                        // Category header
                        HStack {
                            Image(systemName: categoryIcon(for: category.name))
                                .font(.title2)
                                .foregroundColor(.accentColor)
                            
                            Text(category.name)
                                .font(.headline)
                            
                            Spacer()
                        }
                        
                        // Shortcuts list
                        VStack(spacing: 8) {
                            ForEach(category.shortcuts, id: \.key) { shortcut in
                                ShortcutRow(shortcut: shortcut)
                            }
                        }
                        .padding(.leading, 32) // Align with icon
                    }
                    .padding(.vertical, 8)
                }
                
                Spacer()
            }
            .padding()
        }
    }
    
    private func categoryIcon(for categoryName: String) -> String {
        switch categoryName {
        case "Sessions & Tabs":
            return "rectangle.on.rectangle"
        case "Navigation":
            return "arrow.left.arrow.right"
        case "Search & Find":
            return "magnifyingglass"
        case "View":
            return "eye"
        default:
            return "keyboard"
        }
    }
}

struct ShortcutRow: View {
    let shortcut: KeyboardShortcut
    
    var body: some View {
        HStack {
            Text(shortcut.description)
                .font(.system(size: 14))
            
            Spacer()
            
            // Keyboard shortcut display
            HStack(spacing: 4) {
                ForEach(shortcut.keyComponents, id: \.self) { component in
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
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
        )
    }
}

struct ShortcutCategory {
    let name: String
    let shortcuts: [KeyboardShortcut]
}

struct KeyboardShortcut {
    let key: String
    let description: String
    
    var keyComponents: [String] {
        // Parse the key string and return individual components
        var components: [String] = []
        
        if key.contains("⇧") {
            components.append("⇧")
        }
        if key.contains("⌘") {
            components.append("⌘")
        }
        if key.contains("⌥") {
            components.append("⌥")
        }
        if key.contains("⌃") {
            components.append("⌃")
        }
        
        // Add the main key (last character that's not a modifier)
        let mainKey = key.replacingOccurrences(of: "⇧", with: "")
                        .replacingOccurrences(of: "⌘", with: "")
                        .replacingOccurrences(of: "⌥", with: "")
                        .replacingOccurrences(of: "⌃", with: "")
        
        if !mainKey.isEmpty {
            components.append(mainKey)
        }
        
        return components
    }
}

#Preview {
    ShortcutsSettingsView()
        .frame(width: 500, height: 600)
}
