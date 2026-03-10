//
//  FaviconFetcher.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/10/25.
//

import Foundation
import SwiftUI

class FaviconFetcher: ObservableObject {
    static let shared = FaviconFetcher()
    
    private let cache = NSCache<NSString, NSImage>()
    private let urlSession = URLSession.shared
    
    private init() {
        cache.countLimit = 100 // Limit cache size
    }
    
    /// Synchronously check if favicon is cached - use this to avoid showing loading indicator unnecessarily
    func getCachedFavicon(for url: String) -> NSImage? {
        guard let baseURL = URL(string: url),
              let host = baseURL.host else {
            return nil
        }
        let cacheKey = NSString(string: host)
        return cache.object(forKey: cacheKey)
    }
    
    /// Check if favicon is cached for a given host
    func isCached(for url: String) -> Bool {
        return getCachedFavicon(for: url) != nil
    }
    
    func fetchFavicon(for url: String, completion: @escaping (NSImage?) -> Void) {
        guard let baseURL = URL(string: url),
              let host = baseURL.host else {
            completion(nil)
            return
        }
        
        // Check cache first
        let cacheKey = NSString(string: host)
        if let cachedImage = cache.object(forKey: cacheKey) {
            completion(cachedImage)
            return
        }
        
        // Try multiple favicon URLs in order of preference
        let faviconURLs = [
            "https://\(host)/favicon.ico",
            "https://\(host)/apple-touch-icon.png",
            "https://\(host)/apple-touch-icon-precomposed.png",
            "https://www.google.com/s2/favicons?domain=\(host)&sz=32"
        ]
        
        fetchFaviconFromURLs(faviconURLs, host: host, completion: completion)
    }
    
    private func fetchFaviconFromURLs(_ urls: [String], host: String, completion: @escaping (NSImage?) -> Void) {
        guard !urls.isEmpty else {
            completion(nil)
            return
        }
        
        let currentURL = urls[0]
        let remainingURLs = Array(urls.dropFirst())
        
        guard let url = URL(string: currentURL) else {
            fetchFaviconFromURLs(remainingURLs, host: host, completion: completion)
            return
        }
        
        var request = URLRequest(url: url)
        request.timeoutInterval = 5.0
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        
        urlSession.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self,
                  let data = data,
                  let image = NSImage(data: data),
                  error == nil else {
                // Try next URL
                self?.fetchFaviconFromURLs(remainingURLs, host: host, completion: completion)
                return
            }
            
            // Cache the successful result
            let cacheKey = NSString(string: host)
            self.cache.setObject(image, forKey: cacheKey)
            
            DispatchQueue.main.async {
                completion(image)
            }
        }.resume()
    }
    
    func clearCache() {
        cache.removeAllObjects()
    }
}
