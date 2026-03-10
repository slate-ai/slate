//
//  SiteSettingsPopover.swift
//  slate
//
//  Created by AI Assistant on 12/30/24.
//

import SwiftUI
import WebKit

// MARK: - Site Settings Popover
struct SiteSettingsPopover: View {
    let siteInfo: SiteSecurityInfo?
    let webView: WKWebView?
    @Binding var isPresented: Bool
    @StateObject private var contentBlockerManager = ContentBlockerManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Site Information")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Spacer()
                
                Button(action: { isPresented = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                        .imageScale(.medium)
                }
                .buttonStyle(.plain)
            }
            
            Divider()
            
            if let siteInfo = siteInfo {
                // Site URL
                if let url = siteInfo.url {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Host")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(url.host ?? url.absoluteString)
                            .font(.body)
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                    }
                    
                    Divider()
                }
                
                // Security Status
                SiteSecuritySection(siteInfo: siteInfo)
                
                // Content Blocking Toggle (if domain is available)
                if let url = siteInfo.url, let host = url.host {
                    Divider()
                    ContentBlockingSection(
                        domain: host,
                        webView: webView,
                        contentBlockerManager: contentBlockerManager
                    )
                }
                
                // Certificate Information (if available)
                if let certificateInfo = siteInfo.certificateInfo {
                    Divider()
                    CertificateInfoSection(certificateInfo: certificateInfo)
                }
            } else {
                Text("No site information available")
                    .font(.body)
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background(.ultraThinMaterial)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
    }
}

// MARK: - Site Security Section
struct SiteSecuritySection: View {
    let siteInfo: SiteSecurityInfo
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connection Security")
                .font(.caption)
                .foregroundColor(.secondary)
            
            HStack(spacing: 8) {
                Image(systemName: siteInfo.connectionType.iconName)
                    .foregroundColor(colorForConnectionType(siteInfo.connectionType))
                    .imageScale(.medium)
                
                Text(siteInfo.connectionType.displayName)
                    .font(.body)
                    .foregroundColor(.primary)
                
                Spacer()
            }
            
            // Additional security details
            if siteInfo.isSecure {
                Text("Your connection to this site is encrypted and authenticated using TLS.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Your connection to this site is not secure. Information sent to this site could be seen by others.")
                    .font(.caption)
                    .foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    
    private func colorForConnectionType(_ type: SiteSecurityInfo.ConnectionType) -> Color {
        switch type {
        case .secure:
            return .green
        case .insecure:
            return .red
        case .unknown:
            return .orange
        }
    }
}

// MARK: - Certificate Information Section
struct CertificateInfoSection: View {
    let certificateInfo: CertificateInfo
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Certificate")
                .font(.caption)
                .foregroundColor(.secondary)
            
            // Certificate summary
            VStack(alignment: .leading, spacing: 4) {
                if let commonName = certificateInfo.commonName {
                    CertificateRow(label: "Issued to", value: commonName)
                }
                
                if let issuer = certificateInfo.issuer {
                    CertificateRow(label: "Issued by", value: issuer)
                }
                
                if let validTo = certificateInfo.validTo {
                    CertificateRow(label: "Valid until", value: {
                        let formatter = DateFormatter()
                        formatter.dateStyle = .medium
                        return formatter.string(from: validTo)
                    }())
                    
                    // Show expiry warning if needed
                    if let daysUntilExpiry = certificateInfo.daysUntilExpiry {
                        if daysUntilExpiry < 30 {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                    .imageScale(.small)
                                Text("Expires in \(daysUntilExpiry) days")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Certificate Row
struct CertificateRow: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption)
                .foregroundColor(.primary)
                .textSelection(.enabled)
                .lineLimit(2)
        }
    }
}

// MARK: - Content Blocking Section
struct ContentBlockingSection: View {
    let domain: String
    let webView: WKWebView?
    @ObservedObject var contentBlockerManager: ContentBlockerManager
    
    @State private var isContentBlockingEnabled: Bool = true
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Content Blocking")
                .font(.caption)
                .foregroundColor(.secondary)
            
            HStack(spacing: 12) {
                Toggle(isOn: $isContentBlockingEnabled) {
                    EmptyView()
                }
                .toggleStyle(.switch)
                .onChange(of: isContentBlockingEnabled) { oldValue, newValue in
                    handleToggleChange(newValue)
                }
                .onAppear {
                    // Initialize state based on current settings
                    isContentBlockingEnabled = !contentBlockerManager.isContentBlockingDisabled(forDomain: domain)
                }
                
                HStack(spacing: 8) {
                    Image(systemName: isContentBlockingEnabled ? "shield.fill" : "shield.slash.fill")
                        .foregroundColor(isContentBlockingEnabled ? .green : .orange)
                        .imageScale(.medium)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Block Ads & Trackers")
                            .font(.body)
                            .foregroundColor(.primary)
                        
                        Text(isContentBlockingEnabled ? "Enabled for this site" : "Disabled for this site")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }
    
    private func handleToggleChange(_ enabled: Bool) {
        if enabled {
            contentBlockerManager.enableContentBlocking(forDomain: domain)
        } else {
            contentBlockerManager.disableContentBlocking(forDomain: domain)
        }
        
        // Apply changes to the current webview if available
        if let webView = webView {
            Task {
                await contentBlockerManager.updateRules(for: webView, domain: domain)
            }
        }
    }
}
