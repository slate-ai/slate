import Foundation
import SwiftUI

@MainActor
final class AutocompleteController: ObservableObject {
    @Published var suggestions: [String] = []
    @Published var isLoading: Bool = false
    @Published var selectedIndex: Int? = nil
    
    private var suggestionTask: Task<Void, Never>? = nil
    
    func onQueryChanged(_ query: String, debounceMs: UInt64 = 200) {
        suggestionTask?.cancel()
        suggestions.removeAll()
        
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isLoading = false
            selectedIndex = nil
            return
        }
        if looksLikeURL(trimmed) {
            isLoading = false
            selectedIndex = nil
            return
        }
        
        isLoading = true
        suggestionTask = Task { [weak self] in
            guard let self = self else { return }
            try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            guard !Task.isCancelled else { return }
            let results = await AutocompleteService.shared.fetchSuggestions(query: trimmed)
            guard !Task.isCancelled else { return }
            self.suggestions = results
            self.isLoading = false
            self.selectedIndex = nil
        }
    }
    
    func moveUp() {
        guard !suggestions.isEmpty else { return }
        if let idx = selectedIndex {
            selectedIndex = idx > 0 ? idx - 1 : suggestions.count - 1
        } else {
            selectedIndex = suggestions.count - 1
        }
    }
    
    func moveDown() {
        guard !suggestions.isEmpty else { return }
        if let idx = selectedIndex {
            selectedIndex = (idx + 1) % suggestions.count
        } else {
            selectedIndex = 0
        }
    }
    
    func clear() {
        suggestions.removeAll()
        isLoading = false
        suggestionTask?.cancel()
        suggestionTask = nil
        selectedIndex = nil
    }
    
    func looksLikeURL(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") { return true }
        if trimmed.contains(" ") { return false }
        return trimmed.contains(".")
    }
}


