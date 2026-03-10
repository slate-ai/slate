import SwiftUI

struct NewSessionView: View {
    
    @Binding var sessionQuery: String // Used for the query text
    let onAdd: (TabType, String) -> Void
    @Binding var isPresented: Bool
    let defaultTabType: TabType
    
    @State private var selectedTab: TabType = .ask
    @State private var isTextFieldFocused = false
    @StateObject private var autocomplete = AutocompleteController()
    
    private var suggestionsHeight: CGFloat {
        let rowHeight: CGFloat = 40
        let visibleRows = min(autocomplete.suggestions.count, 12)
        return CGFloat(visibleRows) * rowHeight
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                tabTypeSelector
                ZStack(alignment: .topLeading) {
                    queryInputField
                    suggestionsView
                        .padding(.top, 44) // below 40pt field + small gap
                }
                Spacer()
            }
            .padding(20)
            .onAppear {
                selectedTab = defaultTabType
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isTextFieldFocused = true
                }
            }
            .onChange(of: defaultTabType) { _, newValue in
                // Defer to avoid modifying state during view update
                DispatchQueue.main.async {
                    selectedTab = newValue
                }
            }
            .onChange(of: sessionQuery) { _, newValue in
                autocomplete.onQueryChanged(newValue)
            }
        }
        .frame(width: 840, height: 160 + suggestionsHeight)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThickMaterial)
                .shadow(color: Color.black.opacity(0.3), radius: 12, x: 0, y: 30)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.18), lineWidth: 1)
        )
        .offset(y: (suggestionsHeight / 2) - 100)
    }

    private var tabTypeSelector: some View {
        HStack(spacing: 8) {
            ForEach(TabType.allCases.filter { !$0.instance.hidden }) { tab in
                Button(action: { selectedTab = tab }) {
                    Image(systemName: tab.instance.icon)
                        .foregroundStyle(.secondary)
                    Text(tab.instance.title)
                        .lineLimit(1)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(selectedTab == tab ? Color.primary : Color.secondary)
                }
                .buttonStyle(PlainButtonStyle())
                .frame(minWidth: 60)
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(selectedTab == tab ? Color.gray.opacity(0.2) : Color.clear)
                )
            }
        }
        .padding(.top, 8)
    }

    private var queryInputField: some View {
        CustomTextField(
            text: $sessionQuery,
            placeholder: "Ask anything or enter a URL",
            onCommit: {
                let textToSubmit: String
                if let idx = autocomplete.selectedIndex, idx >= 0, idx < autocomplete.suggestions.count {
                    textToSubmit = autocomplete.suggestions[idx]
                } else {
                    textToSubmit = sessionQuery
                }
                if !textToSubmit.isEmpty {
                    onAdd(selectedTab, textToSubmit)
                    isPresented = false
                    clearSuggestions()
                }
            },
            onCancel: {
                sessionQuery = ""
                isPresented = false
                clearSuggestions()
            },
            onMoveUp: {
                autocomplete.moveUp()
            },
            onMoveDown: {
                autocomplete.moveDown()
            },
            isFocused: $isTextFieldFocused
        )
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Color.white)
        .cornerRadius(8)
        .shadow(color: Color.black.opacity(0.07), radius: 1, x: 0, y: 2)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.18), lineWidth: 1)
        )
    }

    private var suggestionsView: some View {
        AutocompleteSuggestionsList(
            controller: autocomplete,
            maxRows: 7,
            onSelect: { suggestion in
                sessionQuery = suggestion
                onAdd(selectedTab, suggestion)
                isPresented = false
                clearSuggestions()
            }
        )
        .frame(height: max(0, suggestionsHeight))
    }

    private func clearSuggestions() {
        autocomplete.clear()
    }

    private var addButton: some View {
        Button("Add Session") {
            if !sessionQuery.isEmpty {
                onAdd(selectedTab, sessionQuery)
                isPresented = false
            }
        }
        .buttonStyle(.borderedProminent)
    }
}

#Preview {
    NewSessionView(
        sessionQuery: .constant(""),
        onAdd: { _,_  in },
        isPresented: .constant(true),
        defaultTabType: .ask
    )
} 
