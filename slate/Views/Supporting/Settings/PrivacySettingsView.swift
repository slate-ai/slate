//
//  PrivacySettingsView.swift
//  slate
//
//  Created by Assistant on 10/7/25.
//

import SwiftUI
import WebKit

struct PrivacySettingsView: View {
    @StateObject private var contentBlocker = ContentBlockerManager.shared
    @State private var isRecompiling = false
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                
                // Content Blocking Section
                VStack(alignment: .leading, spacing: 20) {
                    // Ad Blocking
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.system(size: 20))
                                .foregroundColor(contentBlocker.isAdBlockingEnabled ? .blue : .secondary)
                                .frame(width: 32)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Ad Blocking")
                                        .font(.system(size: 15, weight: .semibold))
                                    
                                    Spacer()
                                    
                                    Toggle("", isOn: $contentBlocker.isAdBlockingEnabled)
                                        .toggleStyle(.switch)
                                        .labelsHidden()
                                }
                                
                                Text("Blocks advertisements and promotional content from displaying on websites")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(10)
                    
                    // Tracking Protection
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 20))
                                .foregroundColor(contentBlocker.isTrackingProtectionEnabled ? .purple : .secondary)
                                .frame(width: 32)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Tracking Protection")
                                        .font(.system(size: 15, weight: .semibold))
                                    
                                    Spacer()
                                    
                                    Toggle("", isOn: $contentBlocker.isTrackingProtectionEnabled)
                                        .toggleStyle(.switch)
                                        .labelsHidden()
                                }
                                
                                Text("Prevents analytics, trackers, and third-party scripts from monitoring your browsing activity")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(10)
                }
                
                Divider()
                
                // // Filter Lists Information
                // VStack(alignment: .leading, spacing: 12) {
                //     HStack {
                //         Image(systemName: "doc.text.fill")
                //             .font(.system(size: 16))
                //             .foregroundColor(.blue)
                        
                //         Text("Filter Lists")
                //             .font(.system(size: 15, weight: .semibold))
                        
                //         Spacer()
                        
                //         if contentBlocker.isUpdating {
                //             HStack(spacing: 6) {
                //                 ProgressView()
                //                     .scaleEffect(0.6)
                //                 Text("Updating...")
                //                     .font(.system(size: 11))
                //                     .foregroundColor(.secondary)
                //             }
                //         } else if let lastUpdate = contentBlocker.lastUpdateDate {
                //             Text("Updated \(timeAgo(from: lastUpdate))")
                //                 .font(.system(size: 11))
                //                 .foregroundColor(.secondary)
                //         }
                //     }
                    
                //     VStack(alignment: .leading, spacing: 12) {
                //         // Ad Blocking Filters
                //         VStack(alignment: .leading, spacing: 6) {
                //             HStack(spacing: 6) {
                //                 Image(systemName: "shield.fill")
                //                     .font(.system(size: 11))
                //                     .foregroundColor(.blue)
                //                 Text("Ad Blocking Filters")
                //                     .font(.system(size: 12, weight: .semibold))
                //                     .foregroundColor(.secondary)
                //             }
                            
                //             VStack(alignment: .leading, spacing: 6) {
                //                 InfoRow(
                //                     icon: "circle.fill",
                //                     title: "EasyList",
                //                     description: "Primary ad blocking filter (~60k rules)"
                //                 )
                                
                //                 InfoRow(
                //                     icon: "circle.fill",
                //                     title: "uBlock Origin Filters",
                //                     description: "Additional uBlock-specific ad rules"
                //                 )
                                
                //                 InfoRow(
                //                     icon: "circle.fill",
                //                     title: "AdGuard Generic",
                //                     description: "Generic ad blocking (without EasyList overlap)"
                //                 )
                //             }
                //             .padding(.leading, 12)
                //         }
                        
                //         Divider()
                //             .padding(.vertical, 4)
                        
                //         // Privacy Filters
                //         VStack(alignment: .leading, spacing: 6) {
                //             HStack(spacing: 6) {
                //                 Image(systemName: "eye.slash.fill")
                //                     .font(.system(size: 11))
                //                     .foregroundColor(.purple)
                //                 Text("Privacy Protection Filters")
                //                     .font(.system(size: 12, weight: .semibold))
                //                     .foregroundColor(.secondary)
                //             }
                            
                //             VStack(alignment: .leading, spacing: 6) {
                //                 InfoRow(
                //                     icon: "circle.fill",
                //                     title: "EasyPrivacy",
                //                     description: "Blocks analytics and tracking (~20k rules)"
                //                 )
                                
                //                 InfoRow(
                //                     icon: "circle.fill",
                //                     title: "uBlock Privacy",
                //                     description: "Additional privacy protection rules"
                //                 )
                //             }
                //             .padding(.leading, 12)
                //         }
                //     }
                //     .padding(.leading, 28)
                // }
                // .padding(16)
                // .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                // .cornerRadius(10)
                
                // Advanced Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "gearshape.2.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.orange)
                        
                        Text("Advanced")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    
                    VStack(alignment: .leading, spacing: 12) {
                        Button(action: {
                            recompileRules()
                        }) {
                            HStack {
                                if isRecompiling {
                                    ProgressView()
                                        .scaleEffect(0.7)
                                        .frame(width: 16, height: 16)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text(isRecompiling ? "Updating..." : "Update Filter Lists")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                        .disabled(isRecompiling || contentBlocker.isUpdating)
                        
                        Text("Fetches the latest filter lists from remote sources and recompiles blocking rules. Updates are automatic every 24 hours.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 28)
                }
                .padding(16)
                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                .cornerRadius(10)
            }
            .padding(24)
        }
    }
    
    private func recompileRules() {
        isRecompiling = true
        Task {
            // Clear cached rules to force fresh compilation
            await clearCachedRules()
            // Update filter lists and recompile
            await contentBlocker.recompileRules()
            await MainActor.run {
                isRecompiling = false
            }
        }
    }
    
    private func clearCachedRules() async {
        do {
            try await WKContentRuleListStore.default().removeContentRuleList(forIdentifier: "AdBlockRules")
        } catch {
            // Rule doesn't exist, that's fine
        }
        
        do {
            try await WKContentRuleListStore.default().removeContentRuleList(forIdentifier: "TrackingProtectionRules")
        } catch {
            // Rule doesn't exist, that's fine
        }
    }
    
    private func timeAgo(from date: Date) -> String {
        let calendar = Calendar.current
        let now = Date()
        let components = calendar.dateComponents([.minute, .hour, .day], from: date, to: now)
        
        if let days = components.day, days > 0 {
            return days == 1 ? "1 day ago" : "\(days) days ago"
        } else if let hours = components.hour, hours > 0 {
            return hours == 1 ? "1 hour ago" : "\(hours) hours ago"
        } else if let minutes = components.minute, minutes > 0 {
            return minutes == 1 ? "1 minute ago" : "\(minutes) minutes ago"
        } else {
            return "just now"
        }
    }
}

struct InfoRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: icon == "circle.fill" ? 6 : 14))
                .foregroundColor(icon == "circle.fill" ? .secondary : .blue)
                .frame(width: icon == "circle.fill" ? 12 : 20)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                Text(description)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct BulletPoint: View {
    let text: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    PrivacySettingsView()
        .frame(width: 700, height: 480)
}

