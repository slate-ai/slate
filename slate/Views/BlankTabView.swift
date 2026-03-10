import SwiftUI

struct BlankTabView: View {
    
    @Binding var searchQuery: String
    let onSearch: (TabType, String) -> Void
    let isNewTab: Bool // Whether this is a new tab or an existing one
    
    @State private var selectedTab: TabType = .ask
    @FocusState private var isTextFieldFocused: Bool
    @StateObject private var autocomplete = AutocompleteController()
    @State private var askBoxHeight: CGFloat = 0
    
    private var suggestionsHeight: CGFloat {
        let rowHeight: CGFloat = 40
        let visibleRows = min(autocomplete.suggestions.count, 7)
        return CGFloat(visibleRows) * rowHeight
    }
    
    private var shouldShowSuggestions: Bool {
        return !searchQuery.contains("\n") && !autocomplete.suggestions.isEmpty
    }
    
    var body: some View {
        VStack(spacing: 40) {
            Spacer()

            Text("What's on your mind?")
                .font(.system(size: 36, weight: .medium))
                .foregroundColor(.primary)
            
            mainSearchSection
            
            Spacer()
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                isTextFieldFocused = true
            }
        }
        .onChange(of: searchQuery) { _, newValue in
            if newValue.contains("\n") {
                autocomplete.clear()
            } else {
                autocomplete.onQueryChanged(newValue)
            }
        }
        // Set focused value to enable context-aware keyboard shortcuts
        .focusedValue(\.blankTabContext, BlankTabViewContext(selectedTabType: $selectedTab))
    }
    
    private var mainSearchSection: some View {
        VStack(spacing: 30) {
            searchInputSection
        }
    }
    
    private var searchInputSection: some View {
        VStack(spacing: 20) {
            tabTypeSelector
            ZStack(alignment: .topLeading) {
                searchTextField
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .preference(key: AskBoxHeightPreferenceKey.self, value: geo.size.height)
                        }
                    )
            }
            .overlay(alignment: .topLeading) {
                Group {
                    if shouldShowSuggestions {
                        suggestionsView
                            .frame(height: max(0, suggestionsHeight))
                            .frame(maxWidth: 900, alignment: .topLeading)
                            .offset(y: max(askBoxHeight, 84) + 8) // render below the field without shifting layout
                            .zIndex(1)
                    }
                }
            }
            .frame(maxWidth: 900)
            .frame(height: max(askBoxHeight, 84)) // keep field height constant; suggestions do not affect layout
            .onPreferenceChange(AskBoxHeightPreferenceKey.self) { newHeight in
                // Defer state modification to avoid "Modifying state during view update"
                DispatchQueue.main.async {
                    askBoxHeight = newHeight
                }
            }
        }
    }
    
    private var searchTextField: some View {
        CustomAskBox(
            text: $searchQuery,
            placeholder: "Ask anything or enter a URL",
            onCommit: { query in
                let textToSubmit: String
                if let idx = autocomplete.selectedIndex, idx >= 0, idx < autocomplete.suggestions.count {
                    textToSubmit = autocomplete.suggestions[idx]
                } else {
                    textToSubmit = query
                }
                if !textToSubmit.isEmpty {
                    onSearch(selectedTab, textToSubmit)
                    autocomplete.clear()
                    searchQuery = "" // Clear the text after submission
                }
            },
            isFocused: $isTextFieldFocused,
            onMoveUp: { autocomplete.moveUp() },
            onMoveDown: { autocomplete.moveDown() },
            onEscape: { autocomplete.clear() }
        )
        .frame(maxWidth: 900)
    }
    
    private var suggestionsView: some View {
        AutocompleteSuggestionsList(
            controller: autocomplete,
            maxRows: 7,
            onSelect: { suggestion in
                searchQuery = suggestion
                onSearch(selectedTab, suggestion)
                autocomplete.clear()
                searchQuery = ""
            }
        )
    }
    
    private var tabTypeSelector: some View {
        HStack(spacing: 12) {
            ForEach(TabType.allCases.filter { !$0.instance.hidden }, id: \.self) { tab in
                Button(action: { selectedTab = tab }) {
                    HStack(spacing: 6) {
                        Image(systemName: tab.instance.icon)
                            .font(.system(size: 14))
                        Text(tab.instance.title)
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(selectedTab == tab ? .white : .secondary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(selectedTab == tab ? Color.blue : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(selectedTab == tab ? Color.clear : Color.gray.opacity(0.3), lineWidth: 1)
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
    
    private func performSearch() {
        guard !searchQuery.isEmpty else { return }
        
        onSearch(selectedTab, searchQuery)
    }
}

// PreferenceKey to measure CustomAskBox height precisely
private struct AskBoxHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

#Preview {
    BlankTabView(
        searchQuery: .constant(""),
        onSearch: { _, _ in },
        isNewTab: true
    )
}
