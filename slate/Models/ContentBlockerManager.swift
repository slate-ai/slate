//
//  ContentBlockerManager.swift
//  slate
//
//  Created by Assistant on 10/7/25.
//

import Foundation
import WebKit

@MainActor
class ContentBlockerManager: ObservableObject {
    static let shared = ContentBlockerManager()
    
    // Filter list URLs from uBlock Origin ecosystem
    private let adFilterListURLs = [
        "easylist": "https://easylist.to/easylist/easylist.txt",
        "ublock-filters": "https://ublockorigin.github.io/uAssetsCDN/filters/filters.min.txt",
        "adguard-generic": "https://filters.adtidy.org/extension/ublock/filters/2_without_easylist.txt"
    ]
    
    private let privacyFilterListURLs = [
        "easyprivacy": "https://easylist.to/easylist/easyprivacy.txt",
        "ublock-privacy": "https://ublockorigin.github.io/uAssetsCDN/filters/privacy.min.txt"
    ]
    
    @Published var isAdBlockingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAdBlockingEnabled, forKey: "isAdBlockingEnabled")
            if isAdBlockingEnabled {
                Task { await compileAdBlockRules() }
            } else {
                adBlockRuleList = nil
            }
        }
    }
    
    @Published var isTrackingProtectionEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isTrackingProtectionEnabled, forKey: "isTrackingProtectionEnabled")
            if isTrackingProtectionEnabled {
                Task { await compileTrackingProtectionRules() }
            } else {
                trackingProtectionRuleList = nil
            }
        }
    }
    
    @Published var lastUpdateDate: Date?
    @Published var isUpdating: Bool = false
    
    // Domains where content blocking is disabled
    @Published var disabledDomains: Set<String> {
        didSet {
            saveDisabledDomains()
        }
    }
    
    private(set) var adBlockRuleList: WKContentRuleList?
    private(set) var trackingProtectionRuleList: WKContentRuleList?
    
    private init() {
        // Load settings from UserDefaults (enabled by default)
        self.isAdBlockingEnabled = UserDefaults.standard.object(forKey: "isAdBlockingEnabled") as? Bool ?? true
        self.isTrackingProtectionEnabled = UserDefaults.standard.object(forKey: "isTrackingProtectionEnabled") as? Bool ?? true
        self.lastUpdateDate = UserDefaults.standard.object(forKey: "filterListsLastUpdate") as? Date
        
        // Load disabled domains from UserDefaults
        if let savedDomains = UserDefaults.standard.array(forKey: "contentBlockerDisabledDomains") as? [String] {
            self.disabledDomains = Set(savedDomains)
        } else {
            self.disabledDomains = Set()
        }
        
        // Compile rules on initialization
        Task {
            // Clear old incorrectly formatted rules (one-time migration)
            await clearOldRulesIfNeeded()
            
            // Check if we need to update filter lists (every 24 hours)
            if shouldUpdateFilterLists() {
                await updateFilterLists()
            }
            
            if isAdBlockingEnabled {
                await compileAdBlockRules()
            }
            if isTrackingProtectionEnabled {
                await compileTrackingProtectionRules()
            }
        }
    }
    
    private func clearOldRulesIfNeeded() async {
        // Version for the new url-filter format with case-insensitive matching and improved parsing
        let currentRulesVersion = 4
        let savedVersion = UserDefaults.standard.integer(forKey: "contentBlockingRulesVersion")
        
        if savedVersion < currentRulesVersion {
            // Remove old compiled rules
            do {
                try await WKContentRuleListStore.default().removeContentRuleList(forIdentifier: "AdBlockRules")
            } catch {
                // No old rules to remove
            }
            
            do {
                try await WKContentRuleListStore.default().removeContentRuleList(forIdentifier: "TrackingProtectionRules")
            } catch {
                // No old rules to remove
            }
            
            // Update version
            UserDefaults.standard.set(currentRulesVersion, forKey: "contentBlockingRulesVersion")
        }
    }
    
    private func shouldUpdateFilterLists() -> Bool {
        guard let lastUpdate = lastUpdateDate else {
            return true // Never updated
        }
        let daysSinceUpdate = Calendar.current.dateComponents([.day], from: lastUpdate, to: Date()).day ?? 0
        return daysSinceUpdate >= 1 // Update every 24 hours
    }
    
    // MARK: - Rule Compilation
    
    private func compileAdBlockRules() async {
        do {
            let ruleList = try await WKContentRuleListStore.default().contentRuleList(forIdentifier: "AdBlockRules")
            self.adBlockRuleList = ruleList
        } catch {
            // Rules not cached, compile from scratch
            let rules = generateAdBlockRules()
            
            do {
                let ruleList = try await WKContentRuleListStore.default().compileContentRuleList(
                    forIdentifier: "AdBlockRules",
                    encodedContentRuleList: rules
                )
                self.adBlockRuleList = ruleList
                print("✅ Ad blocking rules compiled successfully")
            } catch {
                print("❌ Failed to compile ad blocking rules: \(error.localizedDescription)")
            }
        }
    }
    
    private func compileTrackingProtectionRules() async {
        do {
            let ruleList = try await WKContentRuleListStore.default().contentRuleList(forIdentifier: "TrackingProtectionRules")
            self.trackingProtectionRuleList = ruleList
        } catch {
            // Rules not cached, compile from scratch
            let rules = generateTrackingProtectionRules()
            
            do {
                let ruleList = try await WKContentRuleListStore.default().compileContentRuleList(
                    forIdentifier: "TrackingProtectionRules",
                    encodedContentRuleList: rules
                )
                self.trackingProtectionRuleList = ruleList
                print("✅ Tracking protection rules compiled successfully")
            } catch {
                print("❌ Failed to compile tracking protection rules: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Filter List Management
    
    private func getCacheDirectory() -> URL? {
        guard let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let filterCacheDir = cacheDir.appendingPathComponent("FilterLists", isDirectory: true)
        try? FileManager.default.createDirectory(at: filterCacheDir, withIntermediateDirectories: true)
        return filterCacheDir
    }
    
    private func getCachedFilterList(name: String) -> String? {
        guard let cacheDir = getCacheDirectory() else { return nil }
        let filePath = cacheDir.appendingPathComponent("\(name).txt")
        return try? String(contentsOf: filePath, encoding: .utf8)
    }
    
    private func saveCachedFilterList(name: String, content: String) {
        guard let cacheDir = getCacheDirectory() else { return }
        let filePath = cacheDir.appendingPathComponent("\(name).txt")
        try? content.write(to: filePath, atomically: true, encoding: .utf8)
    }
    
    func updateFilterLists() async {
        isUpdating = true
        
        // Download ad blocking filter lists
        for (name, urlString) in adFilterListURLs {
            guard let url = URL(string: urlString) else { continue }
            
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let content = String(data: data, encoding: .utf8) {
                    saveCachedFilterList(name: name, content: content)
                }
            } catch {
                print("❌ Failed to download ad filter \(name): \(error.localizedDescription)")
            }
        }
        
        // Download privacy filter lists
        for (name, urlString) in privacyFilterListURLs {
            guard let url = URL(string: urlString) else { continue }
            
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let content = String(data: data, encoding: .utf8) {
                    saveCachedFilterList(name: name, content: content)
                }
            } catch {
                print("❌ Failed to download privacy filter \(name): \(error.localizedDescription)")
            }
        }
        
        lastUpdateDate = Date()
        UserDefaults.standard.set(lastUpdateDate, forKey: "filterListsLastUpdate")
        isUpdating = false
    }
    
    // MARK: - Rule Generation
    
    private func parseAdBlockFilterList() -> [String] {
        var domains: [String] = []
        
        // Parse all ad blocking filter lists
        for (name, _) in adFilterListURLs {
            if let filterContent = getCachedFilterList(name: name) {
                domains.append(contentsOf: parseFilterListContent(filterContent))
            }
        }
        
        return Array(Set(domains)) // Remove duplicates across all lists
    }
    
    private func parseFilterListContent(_ content: String) -> [String] {
        var domains: [String] = []
        let lines = content.components(separatedBy: .newlines)
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            // Skip comments and empty lines
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("!"),
                  !trimmed.hasPrefix("["),
                  !trimmed.hasPrefix("#") else {
                continue
            }
            
            // Parse different Adblock Plus rule formats
            var extractedDomain: String? = nil
            
            // Format 1: ||domain.com^ (most common)
            if trimmed.hasPrefix("||") {
                var domain = trimmed
                    .replacingOccurrences(of: "||", with: "")
                    .components(separatedBy: "^").first?
                    .components(separatedBy: "$").first?
                    .components(separatedBy: "/").first ?? ""
                
                // Remove port if present
                if let portIndex = domain.firstIndex(of: ":") {
                    domain = String(domain[..<portIndex])
                }
                
                extractedDomain = domain
            }
            // Format 2: |https://domain.com or |http://domain.com
            else if trimmed.hasPrefix("|http://") || trimmed.hasPrefix("|https://") {
                let withoutPipe = trimmed.dropFirst()
                if let url = URL(string: String(withoutPipe)),
                   let host = url.host {
                    extractedDomain = host
                }
            }
            // Format 3: Lines that look like domains (contains dots, no spaces)
            else if !trimmed.contains(" ") && trimmed.contains(".") && 
                    !trimmed.contains("*") && !trimmed.contains("##") &&
                    !trimmed.contains("#@#") && !trimmed.hasPrefix("@@") {
                // Extract domain-like patterns
                let cleaned = trimmed
                    .components(separatedBy: "^").first?
                    .components(separatedBy: "$").first?
                    .components(separatedBy: "/").first ?? ""
                
                if cleaned.contains(".") {
                    extractedDomain = cleaned
                }
            }
            
            // Validate and add domain
            if let domain = extractedDomain?.lowercased(),
               !domain.isEmpty,
               domain.contains("."),
               !domain.hasPrefix("."),
               !domain.hasSuffix("."),
               domain.count < 255, // Max domain length
               domain.count > 3, // Minimum valid domain length
               !domain.contains("*"),
               !domain.contains("?"),
               !domain.contains("$"), // Filter options
               !domain.contains("|"), // Pipe character
               !domain.contains("("), // Parentheses
               !domain.contains(")"),
               !domain.contains("["), // Brackets
               !domain.contains("]"),
               !domain.contains(","), // Commas (filter options)
               !domain.contains("="), // Equals (filter options)
               !domain.contains(" "), // Spaces
               !domain.hasPrefix("-"), // Starts with dash
               !domain.hasSuffix("-") { // Ends with dash
                domains.append(domain)
            }
        }
        
        return Array(Set(domains)) // Remove duplicates
    }
    
    private func generateAdBlockRules() -> String {
        // Get domains from cached filter lists
        let domains = parseAdBlockFilterList()
        
        // If no cached lists, use fallback minimal list
        let domainsToBlock = domains.isEmpty ? getFallbackAdDomains() : domains
        
        var rules: [[String: Any]] = []
        
        // Block domains (limit to keep JSON size under 5MB and rules under 50k)
        // WebKit's YARR engine has limitations, so we use fewer, simpler rules
        let maxRules = 15000  // Reduced from 30000 to keep JSON size manageable
        
        for domain in domainsToBlock.prefix(maxRules) {
            // Escape special regex characters in domain
            // Domains are already lowercased during parsing, so no need for (?i)
            let escapedDomain = domain
                .replacingOccurrences(of: ".", with: "\\.")
                .replacingOccurrences(of: "-", with: "\\-")
            
            // Simpler pattern without case-insensitive flag (domains already lowercase)
            // Matches: domain.com, www.domain.com, sub.domain.com
            let urlFilter = ".*[:/]([^/]*\\.)?(\(escapedDomain))"
            
            rules.append([
                "trigger": [
                    "url-filter": urlFilter,
                    "resource-type": ["script", "image", "style-sheet"],
                    "load-type": ["third-party"]
                ],
                "action": [
                    "type": "block"
                ]
            ])
        }
        
        // Convert to JSON
        if let jsonData = try? JSONSerialization.data(withJSONObject: rules, options: .prettyPrinted),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            return jsonString
        }
        
        return "[]"
    }
    
    private func getFallbackAdDomains() -> [String] {
        // Minimal fallback list if remote lists aren't available
        return [
            // Major ad networks
            "doubleclick.net",
            "googleadservices.com",
            "googlesyndication.com",
            "pagead2.googlesyndication.com",
            "advertising.com",
            "adnxs.com",
            "outbrain.com",
            "taboola.com",
            "scorecardresearch.com",
            "criteo.com",
            "amazon-adsystem.com",
            
            // Amazon S3 ad domains
            "adtago.s3.amazonaws.com",
            "analyticsengine.s3.amazonaws.com",
            "analytics.s3.amazonaws.com",
            "advice-ads.s3.amazonaws.com",
            
            // DoubleClick subdomains
            "ad.doubleclick.net",
            "stats.g.doubleclick.net",
            "static.doubleclick.net",
            "m.doubleclick.net",
            "mediavisor.doubleclick.net"
        ]
    }
    
    private func parseTrackingProtectionFilterList() -> [String] {
        var domains: [String] = []
        
        // Parse all privacy filter lists
        for (name, _) in privacyFilterListURLs {
            if let filterContent = getCachedFilterList(name: name) {
                domains.append(contentsOf: parseFilterListContent(filterContent))
            }
        }
        
        return Array(Set(domains)) // Remove duplicates across all lists
    }
    
    private func generateTrackingProtectionRules() -> String {
        // Get domains from cached filter lists
        let domains = parseTrackingProtectionFilterList()
        
        // If no cached lists, use fallback minimal list
        let domainsToBlock = domains.isEmpty ? getFallbackTrackingDomains() : domains
        
        var rules: [[String: Any]] = []
        
        // Block tracking domains (limit to keep JSON size under 5MB)
        // WebKit's YARR engine has limitations, so we use fewer, simpler rules
        let maxRules = 15000  // Reduced from 30000 to keep JSON size manageable
        
        for domain in domainsToBlock.prefix(maxRules) {
            // Escape special regex characters in domain
            // Domains are already lowercased during parsing, so no need for (?i)
            let escapedDomain = domain
                .replacingOccurrences(of: ".", with: "\\.")
                .replacingOccurrences(of: "-", with: "\\-")
            
            // Simpler pattern without case-insensitive flag (domains already lowercase)
            // Matches: domain.com, www.domain.com, sub.domain.com
            let urlFilter = ".*[:/]([^/]*\\.)?(\(escapedDomain))"
            
            rules.append([
                "trigger": [
                    "url-filter": urlFilter,
                    "resource-type": ["script", "image"],
                    "load-type": ["third-party"]
                ],
                "action": [
                    "type": "block"
                ]
            ])
        }
        
        // Convert to JSON
        if let jsonData = try? JSONSerialization.data(withJSONObject: rules, options: .prettyPrinted),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            return jsonString
        }
        
        return "[]"
    }
    
    private func getFallbackTrackingDomains() -> [String] {
        // Minimal fallback list if remote lists aren't available
        return [
            "google-analytics.com",
            "googletagmanager.com",
            "connect.facebook.net",
            "mixpanel.com",
            "hotjar.com",
            "segment.com",
            "amplitude.com",
            "scorecardresearch.com"
        ]
    }
    
    // MARK: - Per-Domain Exception Management
    
    private func saveDisabledDomains() {
        let domainsArray = Array(disabledDomains)
        UserDefaults.standard.set(domainsArray, forKey: "contentBlockerDisabledDomains")
    }
    
    func isContentBlockingDisabled(forDomain domain: String) -> Bool {
        return disabledDomains.contains(domain)
    }
    
    func toggleContentBlocking(forDomain domain: String) {
        if disabledDomains.contains(domain) {
            disabledDomains.remove(domain)
        } else {
            disabledDomains.insert(domain)
        }
    }
    
    func enableContentBlocking(forDomain domain: String) {
        disabledDomains.remove(domain)
    }
    
    func disableContentBlocking(forDomain domain: String) {
        disabledDomains.insert(domain)
    }
    
    // MARK: - Public Methods
    
    nonisolated func applyRules(to configuration: WKWebViewConfiguration, forDomain domain: String? = nil) {
        let contentRuleListStore = configuration.userContentController
        
        // Remove existing rules first
        contentRuleListStore.removeAllContentRuleLists()
        
        // Access the rule lists - they're already compiled and available
        // We use MainActor.assumeIsolated since this is called during configuration setup
        MainActor.assumeIsolated {
            // Check if this domain has content blocking disabled
            let isDisabledForDomain = domain.map { self.disabledDomains.contains($0) } ?? false
            
            if !isDisabledForDomain {
                if self.isAdBlockingEnabled, let adBlockRuleList = self.adBlockRuleList {
                    contentRuleListStore.add(adBlockRuleList)
                }
                
                // Apply tracking protection rules if enabled
                if self.isTrackingProtectionEnabled, let trackingProtectionRuleList = self.trackingProtectionRuleList {
                    contentRuleListStore.add(trackingProtectionRuleList)
                }
            }
        }
    }
    
    /// Apply or remove rules for an existing WebView based on domain
    func updateRules(for webView: WKWebView, domain: String) async {
        let contentRuleListStore = webView.configuration.userContentController
        
        // Remove existing rules first
        contentRuleListStore.removeAllContentRuleLists()
        
        // Check if this domain has content blocking disabled
        let isDisabledForDomain = disabledDomains.contains(domain)
        
        if !isDisabledForDomain {
            if isAdBlockingEnabled, let adBlockRuleList = adBlockRuleList {
                contentRuleListStore.add(adBlockRuleList)
            }
            
            if isTrackingProtectionEnabled, let trackingProtectionRuleList = trackingProtectionRuleList {
                contentRuleListStore.add(trackingProtectionRuleList)
            }
        }
        
        // Reload the page to apply changes
        webView.reload()
    }
    
    func recompileRules() async {
        // Fetch latest filter lists from remote sources
        await updateFilterLists()
        
        // Remove cached rules
        do {
            try await WKContentRuleListStore.default().removeContentRuleList(forIdentifier: "AdBlockRules")
        } catch {
            // No cached rules to remove
        }
        
        do {
            try await WKContentRuleListStore.default().removeContentRuleList(forIdentifier: "TrackingProtectionRules")
        } catch {
            // No cached rules to remove
        }
        
        // Recompile with fresh filter lists
        if isAdBlockingEnabled {
            await compileAdBlockRules()
        }
        if isTrackingProtectionEnabled {
            await compileTrackingProtectionRules()
        }
    }
    
    func getBlockedResourceCount() -> (ads: Int, trackers: Int) {
        // This is a placeholder - in a production app, you'd track actual blocks
        // For now, return estimated counts based on enabled features
        return (
            ads: isAdBlockingEnabled ? 0 : 0,
            trackers: isTrackingProtectionEnabled ? 0 : 0
        )
    }
    
    // MARK: - Debug Methods
    
    func debugPrintLoadedDomains() {
        print("=== 🔍 DEBUG: Loaded Filter Domains ===")
        
        let adDomains = parseAdBlockFilterList()
        print("📊 Ad Blocking Domains: \(adDomains.count)")
        if adDomains.isEmpty {
            print("⚠️ No ad domains loaded! Using fallback.")
            let fallback = getFallbackAdDomains()
            print("📋 Fallback domains (\(fallback.count)): \(fallback.prefix(10).joined(separator: ", "))...")
        } else {
            print("📋 Sample domains: \(adDomains.prefix(20).joined(separator: ", "))...")
        }
        
        let trackingDomains = parseTrackingProtectionFilterList()
        print("📊 Tracking Protection Domains: \(trackingDomains.count)")
        if trackingDomains.isEmpty {
            print("⚠️ No tracking domains loaded! Using fallback.")
        } else {
            print("📋 Sample domains: \(trackingDomains.prefix(20).joined(separator: ", "))...")
        }
        
        // Check if specific test domains are in the lists
        let testDomains = [
            "doubleclick.net",
            "google-analytics.com",
            "facebook.com",
            "googleadservices.com",
            "googlesyndication.com"
        ]
        
        print("\n🎯 Test Domain Coverage:")
        for domain in testDomains {
            let inAdList = adDomains.contains(domain)
            let inTrackingList = trackingDomains.contains(domain)
            print("  \(domain): Ad=\(inAdList ? "✅" : "❌") Tracking=\(inTrackingList ? "✅" : "❌")")
        }
        
        print("\n📦 Rule Lists Status:")
        print("  Ad blocking rules compiled: \(adBlockRuleList != nil ? "✅" : "❌")")
        print("  Tracking protection rules compiled: \(trackingProtectionRuleList != nil ? "✅" : "❌")")
        print("  Last update: \(lastUpdateDate?.description ?? "Never")")
        
        print("=======================================\n")
    }
}

