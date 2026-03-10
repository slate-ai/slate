//
//  FindBar.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import SwiftUI
import WebKit

// MARK: - Find Bar View
struct FindBar: View {
    @Binding var searchText: String
    @Binding var isVisible: Bool
    let currentMatch: Int
    let totalMatches: Int
    let onFindNext: () -> Void
    let onFindPrevious: () -> Void
    let onClose: () -> Void
    
    @FocusState private var isSearchFieldFocused: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            // Search text field
            TextField("Find", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.1))
                .cornerRadius(4)
                .focused($isSearchFieldFocused)
                .onSubmit {
                    if searchText.count >= 3 {
                        onFindNext()
                    }
                }
                .frame(width: 200)
            
            // Match count display
            if !searchText.isEmpty {
                if searchText.count < 3 {
                    Text("Type 3+ chars")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(minWidth: 80)
                } else if totalMatches > 0 {
                    Text("\(currentMatch) of \(totalMatches)")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(minWidth: 80)
                } else {
                    Text("No matches")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(minWidth: 80)
                }
            }
            
            // Navigation buttons
            HStack(spacing: 2) {
                Button(action: onFindPrevious) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .disabled(searchText.count < 3 || totalMatches == 0)
                .help("Find Previous (Shift+Cmd+G)")
                
                Button(action: onFindNext) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .disabled(searchText.count < 3 || totalMatches == 0)
                .help("Find Next (Cmd+G)")
            }
            .background(Color.white.opacity(0.05))
            .cornerRadius(4)
            
            Spacer()
            
            // Close button
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help("Close (Escape)")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.1), lineWidth: 1)
        )
        .onAppear {
            // Auto-focus the search field when the find bar appears
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isSearchFieldFocused = true
            }
        }
        .onChange(of: isVisible) { oldValue, newValue in
            if newValue {
                // Focus search field when find bar becomes visible
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isSearchFieldFocused = true
                }
            }
        }
    }
    
}

// MARK: - Find Manager
@MainActor
class FindManager: ObservableObject {
    @Published var isVisible: Bool = false
    @Published var searchText: String = ""
    @Published var currentMatch: Int = 0
    @Published var totalMatches: Int = 0
    
    private weak var webView: WKWebView?
    private var findBarRef: FindBar?
    private var currentMatchIndex: Int = 0
    private var searchDebounceTimer: Timer?
    
    func setWebView(_ webView: WKWebView?) {
        self.webView = webView
    }
    
    func showFindBar() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isVisible = true
        }
    }
    
    func hideFindBar() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isVisible = false
        }
        
        // Clear highlights and reset state
        clearHighlights()
        searchText = ""
        currentMatch = 0
        totalMatches = 0
        currentMatchIndex = 0
    }
    
    func findNext() {
        guard !searchText.isEmpty, totalMatches > 0 else { return }
        
        currentMatchIndex = (currentMatchIndex + 1) % totalMatches
        currentMatch = currentMatchIndex + 1
        highlightCurrentMatch(index: currentMatchIndex)
    }
    
    func findPrevious() {
        guard !searchText.isEmpty, totalMatches > 0 else { return }
        
        currentMatchIndex = (currentMatchIndex - 1 + totalMatches) % totalMatches
        currentMatch = currentMatchIndex + 1
        highlightCurrentMatch(index: currentMatchIndex)
    }
    
    private func highlightAllMatches() {
        guard let webView = webView, !searchText.isEmpty else {
            clearHighlights()
            return
        }
        
        let escapedSearchText = searchText.replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
        
        let highlightScript = """
        (function() {
            try {
                // Remove existing highlights
                var existingHighlights = document.querySelectorAll('.slate-find-highlight, .slate-find-current');
                existingHighlights.forEach(function(el) {
                    var parent = el.parentNode;
                    parent.insertBefore(document.createTextNode(el.textContent), el);
                    parent.removeChild(el);
                    parent.normalize();
                });
                
                // Remove scroll indicators
                var existingIndicators = document.querySelectorAll('.slate-scroll-indicator');
                existingIndicators.forEach(function(el) { el.remove(); });
                
                var searchText = '\(escapedSearchText)';
                if (!searchText || searchText.length === 0) {
                    return { count: 0, positions: [] };
                }
                
                var matches = [];
                var matchPositions = [];
                var walker = document.createTreeWalker(
                    document.body,
                    NodeFilter.SHOW_TEXT,
                    null,
                    false
                );
                
                var textNodes = [];
                var node;
                while (node = walker.nextNode()) {
                    if (node.textContent.trim().length > 0) {
                        textNodes.push(node);
                    }
                }
                
                // Find and highlight matches
                textNodes.forEach(function(textNode) {
                    var text = textNode.textContent;
                    var searchLower = searchText.toLowerCase();
                    var textLower = text.toLowerCase();
                    var index = 0;
                    var fragments = [];
                    var lastIndex = 0;
                    
                    while ((index = textLower.indexOf(searchLower, index)) !== -1) {
                        // Add text before match
                        if (index > lastIndex) {
                            fragments.push({
                                text: text.substring(lastIndex, index),
                                isMatch: false
                            });
                        }
                        
                        // Add match
                        fragments.push({
                            text: text.substring(index, index + searchText.length),
                            isMatch: true
                        });
                        
                        matches.push({
                            text: text.substring(index, index + searchText.length),
                            node: textNode
                        });
                        
                        lastIndex = index + searchText.length;
                        index = lastIndex;
                    }
                    
                    // Add remaining text
                    if (lastIndex < text.length) {
                        fragments.push({
                            text: text.substring(lastIndex),
                            isMatch: false
                        });
                    }
                    
                    // Replace text node with highlighted fragments
                    if (fragments.length > 1) {
                        var parent = textNode.parentNode;
                        var nextSibling = textNode.nextSibling;
                        
                        fragments.forEach(function(fragment) {
                            if (fragment.isMatch) {
                                var highlight = document.createElement('span');
                                highlight.className = 'slate-find-highlight';
                                highlight.style.backgroundColor = '#FFEB3B';
                                highlight.style.color = '#000';
                                highlight.style.borderRadius = '2px';
                                highlight.style.padding = '1px 2px';
                                highlight.textContent = fragment.text;
                                parent.insertBefore(highlight, nextSibling);
                                
                                // Calculate position for scroll indicator
                                var rect = highlight.getBoundingClientRect();
                                var scrollTop = window.pageYOffset || document.documentElement.scrollTop;
                                var scrollHeight = document.documentElement.scrollHeight;
                                var windowHeight = window.innerHeight;
                                var relativePosition = (scrollTop + rect.top) / scrollHeight;
                                
                                matchPositions.push(relativePosition);
                            } else {
                                var textEl = document.createTextNode(fragment.text);
                                parent.insertBefore(textEl, nextSibling);
                            }
                        });
                        
                        parent.removeChild(textNode);
                    }
                });
                
                // Create scroll indicators
                var scrollContainer = document.createElement('div');
                scrollContainer.style.position = 'fixed';
                scrollContainer.style.right = '0';
                scrollContainer.style.top = '0';
                scrollContainer.style.width = '8px';
                scrollContainer.style.height = '100vh';
                scrollContainer.style.pointerEvents = 'none';
                scrollContainer.style.zIndex = '10000';
                scrollContainer.className = 'slate-scroll-indicator-container';
                
                matchPositions.forEach(function(position) {
                    var indicator = document.createElement('div');
                    indicator.className = 'slate-scroll-indicator';
                    indicator.style.position = 'absolute';
                    indicator.style.right = '2px';
                    indicator.style.width = '4px';
                    indicator.style.height = '8px';
                    indicator.style.backgroundColor = '#FF9800';
                    indicator.style.borderRadius = '2px';
                    indicator.style.top = (position * 100) + '%';
                    indicator.style.transform = 'translateY(-50%)';
                    scrollContainer.appendChild(indicator);
                });
                
                if (matchPositions.length > 0) {
                    document.body.appendChild(scrollContainer);
                }
                
                return { count: matches.length, positions: matchPositions };
            } catch (e) {
                console.error('Error highlighting matches:', e);
                return { count: 0, positions: [] };
            }
        })();
        """
        
        webView.evaluateJavaScript(highlightScript) { result, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("Highlight error: \(error)")
                    self.totalMatches = 0
                    self.currentMatch = 0
                } else if let resultDict = result as? [String: Any],
                          let count = resultDict["count"] as? Int {
                    self.totalMatches = count
                    self.currentMatch = count > 0 ? 1 : 0
                    print("Highlighted \(count) matches for '\(self.searchText)'")
                    
                    // Highlight the first match as current
                    if count > 0 {
                        self.highlightCurrentMatch(index: 0)
                    }
                } else {
                    print("Unexpected highlight result: \(String(describing: result))")
                    self.totalMatches = 0
                    self.currentMatch = 0
                }
            }
        }
    }
    
    private func highlightCurrentMatch(index: Int) {
        guard let webView = webView, totalMatches > 0 else { return }
        
        let script = """
        (function() {
            try {
                var highlights = document.querySelectorAll('.slate-find-highlight');
                if (highlights.length === 0 || \(index) >= highlights.length) {
                    return false;
                }
                
                // Reset all highlights to yellow
                highlights.forEach(function(el) {
                    el.style.backgroundColor = '#FFEB3B';
                    el.className = 'slate-find-highlight';
                });
                
                // Highlight current match in orange
                var currentMatch = highlights[\(index)];
                if (currentMatch) {
                    currentMatch.style.backgroundColor = '#FF9800';
                    currentMatch.className = 'slate-find-current';
                    
                    // Scroll to current match
                    currentMatch.scrollIntoView({ 
                        behavior: 'smooth', 
                        block: 'center',
                        inline: 'nearest'
                    });
                    
                    return true;
                }
                return false;
            } catch (e) {
                console.error('Error highlighting current match:', e);
                return false;
            }
        })();
        """
        
        webView.evaluateJavaScript(script) { result, error in
            if let error = error {
                print("Current highlight error: \(error)")
            }
        }
    }
    
    private func clearHighlights() {
        guard let webView = webView else { return }
        
        let clearScript = """
        (function() {
            try {
                // Remove highlights
                var highlights = document.querySelectorAll('.slate-find-highlight, .slate-find-current');
                highlights.forEach(function(el) {
                    var parent = el.parentNode;
                    parent.insertBefore(document.createTextNode(el.textContent), el);
                    parent.removeChild(el);
                    parent.normalize();
                });
                
                // Remove scroll indicators
                var indicators = document.querySelectorAll('.slate-scroll-indicator, .slate-scroll-indicator-container');
                indicators.forEach(function(el) { el.remove(); });
                
                return true;
            } catch (e) {
                console.error('Error clearing highlights:', e);
                return false;
            }
        })();
        """
        
        webView.evaluateJavaScript(clearScript) { result, error in
            if let error = error {
                print("Clear highlights error: \(error)")
            }
        }
    }
    
    func clearSearch() {
        // Cancel any pending search
        searchDebounceTimer?.invalidate()
        searchDebounceTimer = nil
        
        // Clear highlights and reset state
        clearHighlights()
        currentMatch = 0
        totalMatches = 0
        currentMatchIndex = 0
    }
    
    func searchTextDidChange() {
        guard !searchText.isEmpty else {
            clearSearch()
            return
        }
        
        // Cancel previous timer
        searchDebounceTimer?.invalidate()
        
        // Debounce search to avoid too many requests while typing
        searchDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
            DispatchQueue.main.async {
                // Reset match index and highlight all matches
                self.currentMatchIndex = 0
                self.highlightAllMatches()
            }
        }
    }
}

#Preview {
    FindBar(
        searchText: .constant("example"),
        isVisible: .constant(true),
        currentMatch: 1,
        totalMatches: 5,
        onFindNext: {},
        onFindPrevious: {},
        onClose: {}
    )
}
