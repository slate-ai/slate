import SwiftUI

struct CustomAskBox: View {
    @Binding var text: String
    let placeholder: String
    let onCommit: (String) -> Void
    @FocusState.Binding var isFocused: Bool
    var onMoveUp: () -> Void = {}
    var onMoveDown: () -> Void = {}
    var onEscape: () -> Void = {}
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                // Multi-line text field
                ZStack(alignment: .topLeading) {
                    if text.isEmpty && !isFocused {
                        Text(placeholder)
                            .foregroundColor(.secondary)
                            .font(.system(size: 16))
                            .allowsHitTesting(false)
                    }
                    
                    TextEditor(text: $text)
                        .font(.system(size: 16))
                        .background(Color.clear)
                        .scrollContentBackground(.hidden)
                        .focused($isFocused)
                        .onKeyPress { keyPress in
                            if keyPress.key == .return {
                                if keyPress.modifiers.contains(.shift) {
                                    // Shift+Enter: Add newline (let it pass through)
                                    return .ignored
                                } else {
                                    // Enter: Submit
                                    print("Enter: Submit")
                                    DispatchQueue.main.async {
                                        onCommit(text)
                                    }
                                    return .handled
                                }
                            } else if keyPress.key == .upArrow {
                                onMoveUp()
                                return .handled
                            } else if keyPress.key == .downArrow {
                                onMoveDown()
                                return .handled
                            } else if keyPress.key == .escape {
                                onEscape()
                                return .handled
                            }
                            return .ignored
                        }
                }
                .frame(minHeight: 44, maxHeight: 80)
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
                .background(Color.clear)
                
                // Submit button
                Button(action: {
                    onCommit(text)
                }) {
                    Image(systemName: "arrow.up.square.fill")
                        .font(.system(size: 32))
                        .foregroundColor(text.isEmpty ? .secondary : .blue)
                }
                .disabled(text.isEmpty)
                .buttonStyle(PlainButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 25)
                .fill(.white)
                .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 25)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
}