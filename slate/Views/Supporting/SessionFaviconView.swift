//
//  SessionFaviconView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/10/25.
//

import Foundation
import SwiftUI

struct SessionFaviconView: View {
    let session: Session
    let size: CGFloat
    @State private var faviconImage: NSImage?
    @State private var isLoading = false
    
    init(session: Session, size: CGFloat = 16) {
        self.session = session
        self.size = size
    }
    
    var body: some View {
        Group {
            if let firstTab = session.tabs.first {
                if firstTab.type == .web {
                    // For web tabs, show favicon or default globe icon
                    if let faviconImage = faviconImage {
                        Image(nsImage: faviconImage)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: size, height: size)
                    } else if isLoading {
                        // Show loading indicator
                        ProgressView()
                            .scaleEffect(0.5)
                            .frame(width: size, height: size)
                    } else {
                        // Default web icon
                        Image(systemName: "globe")
                            .font(.system(size: size * 0.75))
                            .frame(width: size, height: size)
                            .foregroundColor(Color("Primary"))
                    }
                } else {
                    // For non-web tabs, use SF symbol from TabType
                    Image(systemName: firstTab.type.instance.icon)
                        .font(.system(size: size * 0.75))
                        .frame(width: size, height: size)
                        .foregroundColor(Color("Primary"))
                }
            } else {
                // Fallback for sessions with no tabs
                Image(systemName: "doc.text")
                    .font(.system(size: size * 0.75))
                    .frame(width: size, height: size)
                    .foregroundColor(Color("Secondary"))
            }
        }
        .onAppear {
            // Defer to avoid modifying state during view update
            DispatchQueue.main.async {
                loadFaviconIfNeeded()
            }
        }
        .onChange(of: session.tabs.first?.url) { oldValue, newValue in
            // Reload favicon when first tab's URL changes
            // Defer to avoid modifying state during view update
            if newValue != oldValue {
                DispatchQueue.main.async {
                    faviconImage = nil
                    loadFaviconIfNeeded()
                }
            }
        }
        .onChange(of: session.tabs.first?.faviconURL) { oldValue, newValue in
            // Load favicon when faviconURL is set
            // Defer to avoid modifying state during view update
            if newValue != oldValue && newValue != nil {
                DispatchQueue.main.async {
                    loadFaviconFromURL(newValue!)
                }
            }
        }
    }
    
    private func loadFaviconIfNeeded() {
        guard let firstTab = session.tabs.first,
              firstTab.type == .web else { return }
        
        // If we have a stored favicon URL, use it
        if let faviconURL = firstTab.faviconURL {
            loadFaviconFromURL(faviconURL)
            return
        }
        
        // Otherwise, try to fetch from the main URL
        guard let url = firstTab.url, !url.isEmpty else { return }
        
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
        if let firstTab = session.tabs.first,
           let tabURL = firstTab.url,
           let cachedImage = FaviconFetcher.shared.getCachedFavicon(for: tabURL) {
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
        // Session with web tab
        SessionFaviconView(session: {
            let session = Session(name: "Test Session")
            let tab = Tab(url: "https://www.google.com", type: .web)
            session.tabs.append(tab)
            return session
        }())
        
        // Session with ask tab
        SessionFaviconView(session: {
            let session = Session(name: "Ask Session")
            let tab = Tab(type: .ask)
            session.tabs.append(tab)
            return session
        }())
        
        // Session with no tabs
        SessionFaviconView(session: Session(name: "Empty Session"))
    }
    .padding()
}
