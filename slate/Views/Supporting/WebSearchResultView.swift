//
//  WebSearchResultView.swift
//  slate
//
//  Created for web search tool integration
//

import SwiftUI

// MARK: - Web Search Loading View
/// Shows "Searching for..." with a shimmer effect while web search is in progress
struct WebSearchLoadingView: View {
    let query: String
    @State private var shimmerOffset: CGFloat = -1
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.blue)
            
            if !query.isEmpty {
                Text("Searching for \"\(query)\"")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.primary)
            } else {
                Text("Searching...")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.primary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            ZStack {
                Color(nsColor: .controlBackgroundColor)
                
                // Shimmer effect
                LinearGradient(
                    gradient: Gradient(colors: [
                        .clear,
                        Color.blue.opacity(0.15),
                        .clear
                    ]),
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .offset(x: shimmerOffset * 400)
                .mask(
                    RoundedRectangle(cornerRadius: 10)
                )
            }
        )
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.blue.opacity(0.3), lineWidth: 1)
        )
        .onAppear {
            // Start shimmer animation
            withAnimation(
                .linear(duration: 1.5)
                .repeatForever(autoreverses: false)
            ) {
                shimmerOffset = 2
            }
        }
    }
}

/// A collapsible view for displaying web search results
struct WebSearchResultView: View {
    let searchQuery: String?
    let results: [WebSearchResult]
    let onResultTapped: ((String) -> Void)?
    @State private var isExpanded: Bool = false
    
    init(searchQuery: String?, results: [WebSearchResult], onResultTapped: ((String) -> Void)? = nil) {
        self.searchQuery = searchQuery
        self.results = results
        self.onResultTapped = onResultTapped
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with expand/collapse button
            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.blue)
                    
                    Text("Web Search Results")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Text("(\(results.count))")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .contentShape(Rectangle()) // Make entire area clickable
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            
            // Collapsible content
            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                        WebSearchResultItemView(
                            result: result,
                            index: index + 1,
                            onTapped: onResultTapped
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.blue.opacity(0.075))
        )
    }
}

/// Individual web search result item
struct WebSearchResultItemView: View {
    let result: WebSearchResult
    let index: Int
    let onTapped: ((String) -> Void)?
    @State private var isHovering = false
    
    var domain: String {
        if let url = URL(string: result.url) {
            return url.host ?? result.url
        }
        return result.url
    }
    
    var body: some View {
        Button(action: {
            onTapped?(result.url)
        }) {
            HStack(alignment: .top, spacing: 12) {
                // Numbered badge
                Text("\(index)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.blue))
                    .padding(.top, 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    // Title
                    Text(result.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isHovering ? .blue : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    // URL Link
                    HStack(spacing: 4) {
                        Image(systemName: "link")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundColor(.blue)
                        
                        Text(result.url)
                            .font(.system(size: 12))
                            .foregroundColor(.blue)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    
                    // Last updated
                    if let pageAge = result.pageAge, !pageAge.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text("Last updated: \(pageAge)")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                // External link icon
                Image(systemName: "arrow.up.forward.square")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary.opacity(isHovering ? 1.0 : 0.6))
                    .padding(.top, 2)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovering ? Color.blue.opacity(0.05) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(isHovering ? 0.2 : 0.1), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}

// MARK: - Preview
#Preview {
    VStack(spacing: 16) {
        WebSearchLoadingView(query: "top news today October 15 2025")
            .padding()
        
        WebSearchResultView(
            searchQuery: "SwiftUI best practices",
            results: [
                WebSearchResult(
                    type: "web_search_result",
                    url: "https://www.apple.com/swiftui",
                    title: "SwiftUI - Apple Developer",
                    encryptedContent: nil,
                    pageAge: "2 days ago"
                ),
                WebSearchResult(
                    type: "web_search_result",
                    url: "https://www.hackingwithswift.com/quick-start/swiftui",
                    title: "SwiftUI by Example - Hacking with Swift",
                    encryptedContent: nil,
                    pageAge: "1 week ago"
                ),
                WebSearchResult(
                    type: "web_search_result",
                    url: "https://developer.apple.com/tutorials/swiftui",
                    title: "SwiftUI Tutorials",
                    encryptedContent: nil,
                    pageAge: nil
                )
            ]
        )
        .padding()
    }
    .frame(width: 600)
}

