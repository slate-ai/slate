//
//  SettingsView.swift
//  slate
//
//  Created by Assistant on 9/23/25.
//

import SwiftUI

struct SettingsView: View {
    @State private var selectedTab: SettingsTab = .general
    
    var body: some View {
        VStack(spacing: 0) {
            // Content area
            Group {
                switch selectedTab {
                case .general:
                    GeneralSettingsView()
                case .privacy:
                    PrivacySettingsView()
                case .shortcuts:
                    ShortcutsSettingsView()
                case .ai:
                    AISettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center, spacing: 10) {
                        ForEach(SettingsTab.allCases, id: \.self) { tab in
                            Button(action: {
                                selectedTab = tab
                            }) {
                                VStack(spacing: 4) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 18, weight: .medium))
                                    Text(tab.rawValue)
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundColor(selectedTab == tab ? .primary : .secondary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(selectedTab == tab ? Color.accentColor.opacity(0.15) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer()
                }
            }
        }
        .frame(width: 700, height: 480)
    }
}

enum SettingsTab: String, CaseIterable {
    case general   = "General"
    case privacy   = "Privacy"
    case shortcuts = "Shortcuts"
    case ai        = "AI Models"

    var icon: String {
        switch self {
        case .general:
            return "gearshape"
        case .privacy:
            return "hand.raised.fill"
        case .shortcuts:
            return "keyboard"
        case .ai:
            return "cpu"
        }
    }

    var description: String {
        switch self {
        case .general:
            return "App preferences and behavior"
        case .privacy:
            return "Privacy and security settings"
        case .shortcuts:
            return "Keyboard shortcuts reference"
        case .ai:
            return "AI provider and API key settings"
        }
    }
}


#Preview {
    SettingsView()
}
