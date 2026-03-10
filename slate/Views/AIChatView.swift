//
//  AIChatView.swift
//  slate
//
//  Created by Kuldeep Kapade on 7/11/25.
//

import Foundation
import SwiftData
import SwiftUI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var inputText = ""
    @Published var isLoading = false
    @Published var currentStreamingMessage = ""
    @Published var errorMessage: String?
    @Published var isRateLimited = false
    @Published var rateLimitCountdown: Int = 0
    @Published var rateLimitInfo: RateLimitResponse?
    @Published var currentWebSearchResults: [WebSearchResult] = []
    @Published var currentCitations: [ClaudeCitation] = []
    @Published var currentWebSearchQuery: String?
    @Published var isWebSearchLoading = false // Track if search is in progress
    
    // Track citations by content block index
    private var citationsByBlock: [Int: [ClaudeCitation]] = [:]
    // Accumulate partial JSON for web search query
    private var partialQueryJson = ""
    
    // Throttling for streaming updates to improve scroll performance
    private var pendingStreamingMessage = ""
    private var streamingUpdateTask: Task<Void, Never>?
    private var lastStreamingUpdate = Date.distantPast
    private let streamingThrottleInterval: TimeInterval = 0.08 // ~12 FPS for smooth scrolling
    
    private let aiClient = AIProviderManager.shared
    private let ai: AI
    private let tab: Tab
    var modelContext: ModelContext?
    private var countdownTimer: Timer?
    
    init(ai: AI, tab: Tab, modelContext: ModelContext? = nil) {
        self.ai = ai
        self.tab = tab
        self.modelContext = modelContext
        // Only send initial query if we have a model context and no messages exist
        if let context = modelContext, ai.messages.isEmpty {
            Task {
                await sendInitialQuery()
            }
        }
    }
    
    var messages: [ChatMessage] {
        ai.messages.sorted { $0.timestamp < $1.timestamp }
    }
    
    func updateModelContext(_ newContext: ModelContext) {
        self.modelContext = newContext
        // Automatically send the initial query if no messages exist
        if ai.messages.isEmpty {
            Task {
                await sendInitialQuery()
            }
        }
    }
    
    private func sendInitialQuery() async {
        guard let modelContext = modelContext,
              !ai.initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        
        await sendMessageInternal(message: ai.initialQuery.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    
    func sendMessage() {
        guard let modelContext = modelContext,
              !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isLoading && !isRateLimited else { return }
        
        let message = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        inputText = ""
        
        Task {
            await sendMessageInternal(message: message)
        }
    }
    
    private func sendMessageInternal(message: String) async {
        guard let modelContext = modelContext else { return }
        
        // Set loading state
        await MainActor.run {
            isLoading = true
            currentStreamingMessage = ""
            pendingStreamingMessage = ""
            streamingUpdateTask?.cancel()
            streamingUpdateTask = nil
            lastStreamingUpdate = Date.distantPast
            currentWebSearchResults = []
            currentCitations = []
            currentWebSearchQuery = nil
            isWebSearchLoading = false
            citationsByBlock = [:]
            partialQueryJson = ""
        }
        
        errorMessage = nil
        
        // Add user message
        let userChatMessage = ChatMessage(role: .user, content: message, timestamp: Date())
        userChatMessage.ai = ai
        ai.messages.append(userChatMessage)
        modelContext.insert(userChatMessage)
        
        // Add empty assistant message that will be updated
        let assistantMessage = ChatMessage(role: .assistant, content: "", timestamp: Date())
        assistantMessage.ai = ai
        ai.messages.append(assistantMessage)
        modelContext.insert(assistantMessage)
        
        try? modelContext.save()
        
        // Ensure loading state is still true after adding messages
        await MainActor.run {
            if !isLoading {
                isLoading = true
            }
        }
        
        do {
            // Convert chat messages to API format, excluding empty assistant messages
            let apiMessages = ai.messages
                .filter { !$0.content.isEmpty } // Only send non-empty messages
                .sorted { $0.timestamp < $1.timestamp } // Ensure chronological order
                .map { message in
                    Message(role: message.role.rawValue, content: message.content)
                }
            
            let stream = try await aiClient.streamMessage(messages: apiMessages, tabType: self.tab.type)
            
            // For shopping tabs, respect AppConfig.useStreamingHTML
            if self.tab.type == .shopping {
                if AppConfig.useStreamingHTML {
                    // Streaming: update incrementally
                    for try await event in stream {
                        handleStreamingEvent(event, assistantMessage: assistantMessage, modelContext: modelContext)
                    }
                    // Flush any remaining pending content and finalize the message
                    flushStreamingUpdate(assistantMessage: assistantMessage)
                    finalizeStreamingContent(assistantMessage: assistantMessage)
                    // Final metadata update and save after streaming completes
                    let metadata = MessageMetadata(
                        webSearchQuery: (currentWebSearchQuery?.isEmpty ?? true) ? nil : currentWebSearchQuery,
                        webSearchResults: currentWebSearchResults.isEmpty ? nil : currentWebSearchResults,
                        citations: currentCitations.isEmpty ? nil : currentCitations
                    )
                    assistantMessage.setMetadata(metadata)
                    try? modelContext.save()
                } else {
                    // Non-streaming: accumulate all, update at end
                    var accumulatedContent = ""
                    var lastNonStreamingUpdate = Date.distantPast
                    for try await event in stream {
                        switch event {
                        case .text(let text):
                            accumulatedContent += text
                            // Throttle UI updates for smooth scrolling
                            let now = Date()
                            if now.timeIntervalSince(lastNonStreamingUpdate) >= streamingThrottleInterval {
                                currentStreamingMessage = accumulatedContent
                                lastNonStreamingUpdate = now
                            }
                        case .webSearchStarted(let query):
                            currentWebSearchQuery = query
                            isWebSearchLoading = true
                        case .webSearchQueryUpdate(let partialQuery):
                            // Accumulate partial JSON
                            partialQueryJson += partialQuery
                            // Try to parse the complete query
                            if let completeQuery = extractQueryFromPartialJson(partialQueryJson) {
                                currentWebSearchQuery = completeQuery
                            }
                            isWebSearchLoading = true
                        case .webSearchResults(let results):
                            currentWebSearchResults.append(contentsOf: results)
                        case .citation(let citation, _):
                            currentCitations.append(citation)
                        case .blockEnd(_):
                            // Non-streaming mode doesn't need block-based insertion
                            break
                        }
                    }
                    // Only update the message content when streaming is complete
                    assistantMessage.content = accumulatedContent
                    let metadata = MessageMetadata(
                        webSearchQuery: (currentWebSearchQuery?.isEmpty ?? true) ? nil : currentWebSearchQuery,
                        webSearchResults: currentWebSearchResults.isEmpty ? nil : currentWebSearchResults,
                        citations: currentCitations.isEmpty ? nil : currentCitations
                    )
                    assistantMessage.setMetadata(metadata)
                    try? modelContext.save()
                }
            } else {
                // For non-shopping tabs, update incrementally as before
                for try await event in stream {
                    handleStreamingEvent(event, assistantMessage: assistantMessage, modelContext: modelContext)
                }
                // Flush any remaining pending content and finalize the message
                flushStreamingUpdate(assistantMessage: assistantMessage)
                finalizeStreamingContent(assistantMessage: assistantMessage)
            }
            
            // Final metadata update and save after streaming completes
            let finalMetadata = MessageMetadata(
                webSearchQuery: (currentWebSearchQuery?.isEmpty ?? true) ? nil : currentWebSearchQuery,
                webSearchResults: currentWebSearchResults.isEmpty ? nil : currentWebSearchResults,
                citations: currentCitations.isEmpty ? nil : currentCitations
            )
            assistantMessage.setMetadata(finalMetadata)
            try? modelContext.save()
        } catch {
            
            // Check if it's a rate limit error
            if let aiError = error as? AIError,
               case .rateLimitExceeded(let rateLimitResponse) = aiError {
                assistantMessage.content = "Rate limit exceeded. Please wait before sending another message."
                handleRateLimit(rateLimitResponse)
            }
            // Check if it's a network error and provide retry option
            else if let urlError = error as? URLError, urlError.code == .networkConnectionLost {
                assistantMessage.content = "Network connection lost. Please try again."
                errorMessage = "Network connection lost. Please check your connection and try again."
            } else {
                assistantMessage.content = "Sorry, I encountered an error. Please try again."
                errorMessage = error.localizedDescription
            }
            
            try? modelContext.save()
        }
        
        await MainActor.run {
            isLoading = false
            isWebSearchLoading = false
            currentStreamingMessage = ""
        }
    }
    
    private func handleStreamingEvent(_ event: StreamingEvent, assistantMessage: ChatMessage, modelContext: ModelContext) {
        switch event {
        case .text(let text):
            // Accumulate text in pending buffer
            pendingStreamingMessage += text
            
            // Throttle UI updates for smooth scrolling
            let now = Date()
            let timeSinceLastUpdate = now.timeIntervalSince(lastStreamingUpdate)
            
            if timeSinceLastUpdate >= streamingThrottleInterval {
                // Enough time has passed, update immediately
                flushStreamingUpdate(assistantMessage: assistantMessage)
            } else {
                // Schedule a delayed update if not already scheduled
                if streamingUpdateTask == nil {
                    let delay = streamingThrottleInterval - timeSinceLastUpdate
                    streamingUpdateTask = Task { [weak self] in
                        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            self?.flushStreamingUpdate(assistantMessage: assistantMessage)
                        }
                    }
                }
            }
            
        case .webSearchStarted(let query):
            Task { @MainActor in
                self.currentWebSearchQuery = query
                self.isWebSearchLoading = true
            }
            
        case .webSearchQueryUpdate(let partialQuery):
            // Accumulate partial JSON
            partialQueryJson += partialQuery
            // Try to parse the complete query
            if let completeQuery = extractQueryFromPartialJson(partialQueryJson) {
                Task { @MainActor in
                    self.currentWebSearchQuery = completeQuery
                    self.isWebSearchLoading = true
                }
            } else {
                Task { @MainActor in
                    self.isWebSearchLoading = true
                }
            }
            
        case .webSearchResults(let results):
            Task { @MainActor in
                self.currentWebSearchResults.append(contentsOf: results)
                self.isWebSearchLoading = false
                // Update metadata with accumulated results
                let metadata = MessageMetadata(
                    webSearchQuery: (self.currentWebSearchQuery?.isEmpty ?? true) ? nil : self.currentWebSearchQuery,
                    webSearchResults: self.currentWebSearchResults.isEmpty ? nil : self.currentWebSearchResults,
                    citations: self.currentCitations.isEmpty ? nil : self.currentCitations
                )
                assistantMessage.setMetadata(metadata)
            }
            
        case .citation(let citation, let blockIndex):
            // Store citation with its block index (non-published, so safe to modify directly)
            if citationsByBlock[blockIndex] == nil {
                citationsByBlock[blockIndex] = []
            }
            citationsByBlock[blockIndex]?.append(citation)
            // Defer published state update
            Task { @MainActor in
                self.currentCitations.append(citation)
            }
            
        case .blockEnd(let blockIndex):
            // When a block ends, insert citation markers for all citations in that block
            if let blockCitations = citationsByBlock[blockIndex], !blockCitations.isEmpty {
                
                // Insert citation markers for this block
                for citation in blockCitations {
                    // Create tooltip text with title and URL
                    var tooltip = ""
                    if let title = citation.title {
                        tooltip = title
                    }
                    if let url = citation.url {
                        if !tooltip.isEmpty {
                            tooltip += " - "
                        }
                        tooltip += url
                    }
                    // Escape quotes in tooltip
                    tooltip = tooltip.replacingOccurrences(of: "\"", with: "'")
                    
                    // Insert markdown link with tooltip
                    let marker = " [🔗](\(citation.url ?? "") \"\(tooltip)\")"
                    pendingStreamingMessage += marker
                }
                
                // Flush the update with citation markers
                flushStreamingUpdate(assistantMessage: assistantMessage)
                
                // Update metadata
                let metadata = MessageMetadata(
                    webSearchQuery: (currentWebSearchQuery?.isEmpty ?? true) ? nil : currentWebSearchQuery,
                    webSearchResults: currentWebSearchResults.isEmpty ? nil : currentWebSearchResults,
                    citations: currentCitations.isEmpty ? nil : currentCitations
                )
                assistantMessage.setMetadata(metadata)
                try? modelContext.save()
            }
        }
    }
    
    /// Flushes pending streaming content to the UI (does NOT update message.content to avoid SwiftData observation)
    private func flushStreamingUpdate(assistantMessage: ChatMessage) {
        streamingUpdateTask?.cancel()
        streamingUpdateTask = nil
        
        guard !pendingStreamingMessage.isEmpty else { return }
        
        let contentToFlush = pendingStreamingMessage
        lastStreamingUpdate = Date()
        
        // Only update currentStreamingMessage - the view will use this directly
        // We do NOT update assistantMessage.content during streaming to avoid SwiftData observation overhead
        Task { @MainActor in
            self.currentStreamingMessage = contentToFlush
        }
    }
    
    /// Updates the message content at the end of streaming (triggers SwiftData save)
    private func finalizeStreamingContent(assistantMessage: ChatMessage) {
        assistantMessage.content = pendingStreamingMessage
    }
    
    func retryLastMessage() {
        // Remove the last assistant message if it's empty or has an error
        if let lastMessage = ai.messages.last, lastMessage.role == .assistant {
            if lastMessage.content.isEmpty || lastMessage.content.contains("error") || lastMessage.content.contains("Network connection lost") {
                ai.messages.removeLast()
                try? modelContext?.save()
            }
        }
        
        // Retry the last user message
        if let lastUserMessage = ai.messages.last(where: { $0.role == .user }) {
            inputText = lastUserMessage.content
            sendMessage()
        }
    }
    
    private func handleRateLimit(_ rateLimitResponse: RateLimitResponse) {
        rateLimitInfo = rateLimitResponse
        isRateLimited = true
        rateLimitCountdown = rateLimitResponse.retryAfter
        
        // Start countdown timer
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in
                if self.rateLimitCountdown > 0 {
                    self.rateLimitCountdown -= 1
                } else {
                    self.clearRateLimit()
                }
            }
        }
    }
    
    func clearRateLimit() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        isRateLimited = false
        rateLimitCountdown = 0
        rateLimitInfo = nil
        errorMessage = nil
    }
    
    deinit {
        countdownTimer?.invalidate()
        streamingUpdateTask?.cancel()
    }
    
    /// Extracts the query value from partial JSON like {"query":"top news today"}
    private func extractQueryFromPartialJson(_ partialJson: String) -> String? {
        // Try to find query value between quotes after "query":
        // The partial JSON might look like: {"query":"top news today"} or {"que (incomplete)
        
        // First try to parse as complete JSON
        if let jsonData = partialJson.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([String: String].self, from: jsonData),
           let query = parsed["query"] {
            return query
        }
        
        // Otherwise try to extract what we can from partial JSON
        // Look for pattern: "query":"<value>" or "query": "<value>"
        let pattern = "\"query\"\\s*:\\s*\"([^\"]*)"
        if let regex = try? NSRegularExpression(pattern: pattern, options: []),
           let match = regex.firstMatch(in: partialJson, options: [], range: NSRange(partialJson.startIndex..., in: partialJson)),
           let range = Range(match.range(at: 1), in: partialJson) {
            return String(partialJson[range])
        }
        
        return nil
    }
}

// MARK: - AIChatView
struct AIChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @FocusState private var isInputFocused: Bool
    let ai: AI
    let tab: Tab
    let session: Session
    let onTabCreated: ((Tab) -> Void)? // Callback for when a new tab is created
    let onInAppLinkTapped: ((URL) -> Void)? // Callback for in-app links
    @Environment(\.modelContext) private var modelContext
    
    init(ai: AI, tab: Tab, session: Session, onTabCreated: ((Tab) -> Void)? = nil, onInAppLinkTapped: ((URL) -> Void)? = nil) {
        self.ai = ai
        self.tab = tab
        self.session = session
        self.onTabCreated = onTabCreated
        self.onInAppLinkTapped = onInAppLinkTapped
        // Create view model without model context initially
        self._viewModel = StateObject(wrappedValue: ChatViewModel(ai: ai, tab: tab))
    }
    
    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(spacing: 0) {
                // Rate limit banner
                if viewModel.isRateLimited {
                    rateLimitBanner
                }
                
                // Messages
                MessagesView(viewModel: viewModel, session: session, currentTab: tab, onBranchOut: handleBranchOut, onInAppLinkTapped: onInAppLinkTapped, onTabCreated: onTabCreated, tabType: tab.type)
                
                // Input
                CustomAskBox(
                    text: $viewModel.inputText,
                    placeholder: viewModel.isRateLimited ? "Rate limited - please wait..." : "Ask anything...",
                    onCommit: { message in
                        viewModel.sendMessage()
                    },
                    isFocused: $isInputFocused
                )
                .disabled(viewModel.isRateLimited)
                .padding(.horizontal, 120)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            }
            .frame(minWidth: 600, minHeight: 500)
        }
        .background(.regularMaterial)
        .onAppear {
            // Defer state modifications to avoid "Modifying state during view update"
            DispatchQueue.main.async {
                isInputFocused = true
            }
            // Update the view model with the correct model context
            viewModel.updateModelContext(modelContext)
        }
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") {
                viewModel.errorMessage = nil
            }
            Button("Retry") {
                viewModel.retryLastMessage()
            }
        } message: {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
            }
        }
    }
    
    private var rateLimitBanner: some View {
        HStack {
            Image(systemName: "clock.fill")
                .foregroundColor(.orange)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Rate limit exceeded")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                if viewModel.rateLimitCountdown > 0 {
                    let minutes = viewModel.rateLimitCountdown / 60
                    let seconds = viewModel.rateLimitCountdown % 60
                    
                    if minutes > 0 {
                        Text("Please wait \(minutes)m \(seconds)s before sending another message")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        Text("Please wait \(seconds) seconds before sending another message")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else {
                    Text("You can send messages again now")
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }
            
            Spacer()
            
            if viewModel.rateLimitCountdown <= 0 {
                Button("Dismiss") {
                    viewModel.clearRateLimit()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding()
        .background(Color.orange.opacity(0.1))
        .cornerRadius(8)
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    private func handleBranchOut(_ message: ChatMessage) {
        // Get all messages up to and including the selected message
        let sortedMessages = ai.messages.sorted { $0.timestamp < $1.timestamp }
        guard let messageIndex = sortedMessages.firstIndex(where: { $0.id == message.id }) else { return }
        
        let messagesUpToPoint = Array(sortedMessages.prefix(through: messageIndex))
        
        // Create a summary of the conversation for the new tab
        let conversationSummary = messagesUpToPoint
            .map { "\($0.role.rawValue.capitalized): \($0.content)" }
            .joined(separator: "\n\n")
        
        // Create a new AI instance with the conversation history
        let newAI = AI(initialQuery: "Continue this conversation:\n\n\(conversationSummary)")
        
        // Copy the messages to the new AI instance
        for msg in messagesUpToPoint {
            let newMessage = ChatMessage(role: msg.role, content: msg.content, timestamp: msg.timestamp)
            newMessage.ai = newAI
            newAI.messages.append(newMessage)
        }
        
        // Create a new tab with the branched conversation
        let branchTitle = message.content.count > 50 ?
            "Branch: \(String(message.content.prefix(50)))..." :
            "Branch: \(message.content)"
        let newTab = SessionManager.createTab(
            query: branchTitle,
            tabType: .ask,
            modelContext: modelContext
        )
        newTab.ai = newAI
        
        // Insert the new AI and tab into the model context
        modelContext.insert(newAI)
        modelContext.insert(newTab)
        
        // Add the new tab to the current session
        session.tabs.append(newTab)
        
        try? modelContext.save()
    }
}


// MARK: - Preview
#Preview {
    let modelContext = ModelContext(try! ModelContainer(for: Tab.self))
    let ai = AI(initialQuery: "Initial Query")
    let tab = SessionManager.createTab(
        query: "Test",
        tabType: .ask,
        modelContext: modelContext
    )
    let session = Session(name: "Test Session")
    
    AIChatView(ai: ai, tab: tab, session: session)
} 
