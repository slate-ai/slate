import SwiftUI

struct AutocompleteSuggestionsList: View {
    @ObservedObject var controller: AutocompleteController
    let maxRows: Int
    let onSelect: (String) -> Void
    
    var body: some View {
        Group {
            if !controller.suggestions.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(controller.suggestions.prefix(maxRows).enumerated()), id: \.element) { idx, suggestion in
                            Button(action: {
                                onSelect(suggestion)
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundStyle(.secondary)
                                    Text(suggestion)
                                        .font(.system(size: 16, weight: .regular))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                                .background((controller.selectedIndex == idx) ? Color.blue.opacity(0.15) : Color.white)
                            }
                            .buttonStyle(.plain)
                            .onHover { isHovering in
                                if isHovering { controller.selectedIndex = idx }
                            }
                        }
                    }
                }
                .background(Color.white)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.18), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 4)
            }
        }
    }
}


