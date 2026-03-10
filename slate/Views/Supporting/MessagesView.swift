//
//  MessageView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import SwiftUI
import SwiftData
import MarkdownUI

// MARK: - Messages View
struct MessagesView: View {
    @ObservedObject var viewModel: ChatViewModel
    let session: Session?
    let currentTab: Tab? // Current tab for positioning new tabs
    let onBranchOut: ((ChatMessage) -> Void)?
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    let onTabCreated: ((Tab) -> Void)? // Callback for when a new tab is created
    let tabType: TabType?
    
    init(viewModel: ChatViewModel, session: Session? = nil, currentTab: Tab? = nil, onBranchOut: ((ChatMessage) -> Void)? = nil, onInAppLinkTapped: ((URL) -> Void)? = nil, onTabCreated: ((Tab) -> Void)? = nil, tabType: TabType? = nil) {
        self.viewModel = viewModel
        self.session = session
        self.currentTab = currentTab
        self.onBranchOut = onBranchOut
        self.onInAppLinkTapped = onInAppLinkTapped
        self.onTabCreated = onTabCreated
        self.tabType = tabType
    }
    
    private var shouldShowTypingIndicator: Bool {
        // Show typing indicator if isLoading is true OR if there's an empty assistant message
        let lastMessage = viewModel.messages.last
        let isLastMessageAssistant = lastMessage?.role == .assistant
        let isLastMessageEmpty = lastMessage?.content.isEmpty == true
        let hasEmptyAssistantMessage = isLastMessageAssistant && isLastMessageEmpty
        
        return viewModel.isLoading || hasEmptyAssistantMessage
    }
    
    private var shouldShowEmptyState: Bool {
        return viewModel.messages.isEmpty && !shouldShowTypingIndicator
    }
    
    private var enumeratedMessages: [(offset: Int, element: ChatMessage)] {
        return Array(viewModel.messages.enumerated())
    }
    
    private func isMessageStreaming(_ message: ChatMessage, at index: Int) -> Bool {
        let isAssistantMessage = message.role == .assistant
        let isLastMessage = index == viewModel.messages.count - 1
        let isEmptyContent = message.content.isEmpty
        let shouldStream = isEmptyContent || isLastMessage
        
        return viewModel.isLoading && isAssistantMessage && shouldStream
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 0) {
                    if shouldShowEmptyState {
                        EmptyStateView()
                    }
                    
                    ForEach(enumeratedMessages, id: \.element.id) { index, message in
                        let isCurrentlyStreaming = isMessageStreaming(message, at: index)
                        
                        // For streaming messages, pass the streaming content directly
                        // This avoids triggering SwiftData observation on message.content
                        let displayContent = isCurrentlyStreaming ? viewModel.currentStreamingMessage : message.content
                        
                        MessageView(
                            message: message,
                            session: session!,
                            currentTab: currentTab,
                            onBranchOut: onBranchOut,
                            onInAppLinkTapped: onInAppLinkTapped,
                            onTabCreated: onTabCreated,
                            isStreaming: isCurrentlyStreaming,
                            tabType: tabType,
                            streamingWebSearchResults: isCurrentlyStreaming ? viewModel.currentWebSearchResults : nil,
                            streamingWebSearchQuery: isCurrentlyStreaming ? viewModel.currentWebSearchQuery : nil,
                            isWebSearchLoading: isCurrentlyStreaming ? viewModel.isWebSearchLoading : false,
                            streamingCitations: isCurrentlyStreaming ? viewModel.currentCitations : nil,
                            streamingContent: isCurrentlyStreaming ? displayContent : nil
                        )
                        .id(message.id)
                    }
                    
                    if shouldShowTypingIndicator {
                        TypingIndicator()
                            .id("typing")
                    }
                }
                .padding(.horizontal, 120)
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.count) { oldCount, newCount in
                // Only scroll when a new message is added
                if newCount > oldCount, let lastMessage = viewModel.messages.last {
                    // If it's a user message, scroll to it and position it near the top
                    if lastMessage.role == .user {
                        withAnimation(.easeOut(duration: 0.3)) {
                            proxy.scrollTo(lastMessage.id, anchor: .top)
                        }
                    }
                    // If it's an assistant message (response starting), scroll to typing indicator
                    else if lastMessage.role == .assistant {
                        withAnimation(.easeOut(duration: 0.3)) {
                            proxy.scrollTo("typing", anchor: .bottom)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Empty State View
struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "message.circle")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            
            Text("Start a conversation!")
                .font(.title2)
                .foregroundColor(.secondary)
            
            Text("Ask me anything - I'm here to help with coding, writing, analysis, and more.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .padding(.top, 100)
    }
}

// MARK: - Preview
#Preview {
    let ai = AI(initialQuery: "Sample conversation")
    let tab = SessionManager.createTab(
        query: "Sample tab",
        tabType: .ask,
        modelContext: ModelContext(try! ModelContainer(for: Tab.self))
    )
    let viewModel = ChatViewModel(ai: ai, tab: tab, modelContext: ModelContext(try! ModelContainer(for: Tab.self)))
    
    MessagesView(viewModel: viewModel)
}


