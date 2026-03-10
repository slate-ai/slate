//
//  TabIconView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/10/25.
//

import Foundation
import SwiftUI

struct TabIconView: View {
    let tab: Tab
    @State private var faviconImage: NSImage?
    @State private var isLoading = false
    
    var body: some View {
        Group {
            if tab.type == .web {
                // For web tabs, show favicon or default globe icon
                if let faviconImage = faviconImage {
                    Image(nsImage: faviconImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 16, height: 16)
                } else if isLoading {
                    // Show loading indicator only when actually fetching (not cached)
                    ProgressView()
                        .scaleEffect(0.5)
                        .frame(width: 16, height: 16)
                } else {
                    // Default web icon
                    Image(systemName: "globe")
                        .font(.system(size: 12))
                        .frame(width: 16, height: 16)
                        .foregroundColor(Color("Primary"))
                }
            } else {
                // For non-web tabs, use SF symbol from TabType
                Image(systemName: tab.type.instance.icon)
                    .font(.system(size: 12))
                    .frame(width: 16, height: 16)
                    .foregroundColor(Color("Primary"))
            }
        }
        .onAppear {
            // Defer to avoid modifying state during view update
            DispatchQueue.main.async {
                loadFaviconIfNeeded()
            }
        }
        .onChange(of: tab.url) { oldValue, newValue in
            // Reload favicon when URL changes
            // Defer to avoid modifying state during view update
            if tab.type == .web && newValue != oldValue {
                DispatchQueue.main.async {
                    faviconImage = nil
                    loadFaviconIfNeeded()
                }
            }
        }
        .onChange(of: tab.faviconURL) { oldValue, newValue in
            // Load favicon when faviconURL is set
            // Defer to avoid modifying state during view update
            if tab.type == .web && newValue != oldValue && newValue != nil {
                DispatchQueue.main.async {
                    loadFaviconFromURL(newValue!)
                }
            }
        }
    }
    
    private func loadFaviconIfNeeded() {
        guard tab.type == .web else { return }
        
        // If we have a stored favicon URL, use it
        if let faviconURL = tab.faviconURL {
            loadFaviconFromURL(faviconURL)
            return
        }
        
        // Otherwise, try to fetch from the main URL
        guard let url = tab.url, !url.isEmpty else { return }
        
        // Check cache synchronously first to avoid showing loading indicator
        if let cachedImage = FaviconFetcher.shared.getCachedFavicon(for: url) {
            faviconImage = cachedImage
            return
        }
        
        // Only show loading if we actually need to fetch
        isLoading = true
        FaviconFetcher.shared.fetchFavicon(for: url) { image in
            DispatchQueue.main.async {
                self.isLoading = false
                self.faviconImage = image
            }
        }
    }
    
    private func loadFaviconFromURL(_ faviconURL: String) {
        guard let url = URL(string: faviconURL) else { return }
        
        // Check if the main URL's favicon is cached (uses same host)
        if let tabURL = tab.url, let cachedImage = FaviconFetcher.shared.getCachedFavicon(for: tabURL) {
            faviconImage = cachedImage
            return
        }
        
        // Only show loading if we actually need to fetch
        isLoading = true
        
        var request = URLRequest(url: url)
        request.timeoutInterval = 5.0
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                self.isLoading = false
                
                if let data = data, let image = NSImage(data: data) {
                    self.faviconImage = image
                }
            }
        }.resume()
    }
}

#Preview {
    HStack {
        // Web tab with URL
        TabIconView(tab: Tab(url: "https://www.google.com", type: .web))
        
        // Ask tab
        TabIconView(tab: Tab(type: .ask))
        
        // Shopping tab
        TabIconView(tab: Tab(type: .shopping))
        
        // Science tab
        TabIconView(tab: Tab(type: .science))
    }
    .padding()
}
