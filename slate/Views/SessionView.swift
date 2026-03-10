import Foundation
import SwiftUI
import SwiftData
import WebKit

// PreferenceKey for tracking scroll offset
struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// Custom tab shape with small outward curves at the bottom corners
struct TabShape: Shape {
    let isSelected: Bool
    let isFirstTab: Bool
    let cornerRadius: CGFloat = 8
    let curveRadius: CGFloat = 6  // Small curve at bottom corners
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        if isSelected {
            if isFirstTab {
                // First tab: start from bottom left corner without curve
                path.move(to: CGPoint(x: 0, y: rect.maxY))
                
                // Left edge going up (no curve for first tab)
                path.addLine(to: CGPoint(x: 0, y: cornerRadius))
            } else {
                // Other tabs: start from bottom left with small outward curve
                path.move(to: CGPoint(x: -curveRadius, y: rect.maxY))
                
                // Small concave curve at bottom left
                path.addQuadCurve(
                    to: CGPoint(x: 0, y: rect.maxY - curveRadius),
                    control: CGPoint(x: 0, y: rect.maxY)
                )
                
                // Left edge going up
                path.addLine(to: CGPoint(x: 0, y: cornerRadius))
            }
            
            // Top left corner
            path.addQuadCurve(
                to: CGPoint(x: cornerRadius, y: 0),
                control: CGPoint(x: 0, y: 0)
            )
            
            // Top edge
            path.addLine(to: CGPoint(x: rect.maxX - cornerRadius, y: 0))
            
            // Top right corner
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: cornerRadius),
                control: CGPoint(x: rect.maxX, y: 0)
            )
            
            // Right edge going down
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - curveRadius))
            
            // Small concave curve at bottom right
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX + curveRadius, y: rect.maxY),
                control: CGPoint(x: rect.maxX, y: rect.maxY)
            )
            
            // Bottom edge connecting the curves
            if isFirstTab {
                path.addLine(to: CGPoint(x: 0, y: rect.maxY))
            } else {
                path.addLine(to: CGPoint(x: -curveRadius, y: rect.maxY))
            }
            
        } else {
            // For non-selected tabs, use a simple rounded rectangle with only top corners
            path.addRoundedRect(
                in: rect,
                cornerSize: CGSize(width: cornerRadius, height: cornerRadius),
                style: .continuous,
                transform: .identity
            )
            
            // Add a rectangle to cover the bottom corners to make them square
            let bottomRect = CGRect(
                x: 0,
                y: rect.maxY - cornerRadius,
                width: rect.width,
                height: cornerRadius
            )
            path.addRect(bottomRect)
        }
        
        return path
    }
}

struct SessionView: View {
    @Bindable var session: Session
    @State private var selectedTab: Tab?
    @State private var searchQuery: String = "" // Separate binding for search queries in BlankTabView
    @Environment(\.modelContext) private var modelContext
    let onTabSelected: ((Tab) -> Void)?
    @Binding var addNewTab: Bool
    
    // Drag and drop state
    @State private var draggedTab: Tab?
    @State private var dragOffset: CGSize = .zero
    @State private var draggedOverIndex: Int?
    @State private var dragStartIndex: Int?
    @State private var ghostTabPosition: CGPoint = .zero
    
    // Scroll control state
    @State private var scrollToIndex: Int?
    @State private var scrollAnchor: UnitPoint = .leading
    @State private var canScrollLeft: Bool = false
    @State private var canScrollRight: Bool = true
    @State private var scrollViewContentSize: CGSize = .zero
    @State private var scrollViewVisibleSize: CGSize = .zero
    @State private var scrollOffset: CGFloat = 0
    
    // Cached ordered tabs - avoids repeated sorting
    @State private var cachedOrderedTabs: [Tab] = []
    @State private var lastTabsHash: Int = 0

    // Dynamic tab sizing
    private var tabStaticWidth: CGFloat {
        // Icon (16) + leading padding (8) + inter-item spacings (8 + 8)
        // + close button image (~16) + its paddings (4 + 8)
        return 8 + 16 + 8 + 8 + 4 + 16 + 8 // ~= 68
    }
    private var computedTabTitleWidth: CGFloat {
        let totalTabs = max(1, cachedOrderedTabs.count)
        // Approx width for the add tab button; keeps math simple and conservative
        let addButtonApproxWidth: CGFloat = 30
        let availableWidth = max(0, scrollViewVisibleSize.width - addButtonApproxWidth)
        let perTabSlot = availableWidth / CGFloat(totalTabs)
        let maxTitleWidthGivenSlot = max(0, perTabSlot - tabStaticWidth)
        // Cap title width at 168 and allow it to shrink down to 0
        return min(168, maxTitleWidthGivenSlot)
    }
    private var computedTabFullWidth: CGFloat { tabStaticWidth + computedTabTitleWidth }

    var body: some View {
        VStack(spacing: 0) {
            tabBarView
            tabContentView
        }
        .coordinateSpace(name: "sessionView")
        .overlay(ghostTabOverlay)
        .onAppear {
            // Defer all state modifications to avoid "Modifying state during view update"
            DispatchQueue.main.async {
                // Initialize the cached ordered tabs first
                updateCachedOrderedTabs()
                normalizeTabSortIndices()
                
                if selectedTab == nil {
                    // Try to restore the last active tab for this session
                    if let lastActiveTab = session.getLastActiveTab() {
                        selectedTab = lastActiveTab
                        onTabSelected?(lastActiveTab)
                        
                        // Scroll to the restored tab
                        if let index = cachedOrderedTabs.firstIndex(where: { $0.id == lastActiveTab.id }) {
                            scrollAnchor = .center
                            scrollToIndex = index
                        }
                    } else {
                        // Fallback to first tab if no last active tab
                        if let firstTab = cachedOrderedTabs.first {
                            selectedTab = firstTab
                            onTabSelected?(firstTab)
                        }
                    }
                }
            }
            // Button states will be updated automatically via scroll offset tracking
        }
        .onChange(of: addNewTab) { _, newValue in
            if newValue {
                // Defer to avoid modifying state during view update
                DispatchQueue.main.async {
                    addTab()
                    addNewTab = false
                }
            }
        }
        .onChange(of: session.tabs.count) { _, _ in
            // Update cached tabs when count changes
            // Defer to avoid modifying state during view update
            DispatchQueue.main.async {
                updateCachedOrderedTabs()
            }
        }
        .onChange(of: session.id) { _, _ in
            // Session changed - reset state and select appropriate tab
            // This handles the case where we switch sessions without view recreation
            // Defer all state modifications to avoid "Modifying state during view update"
            DispatchQueue.main.async {
                searchQuery = ""
                
                // Update cached tabs for the new session
                updateCachedOrderedTabs()
                
                // Restore the last active tab for the new session
                if let lastActiveTab = session.getLastActiveTab() {
                    selectedTab = lastActiveTab
                    onTabSelected?(lastActiveTab)
                } else {
                    // Fallback to first tab if no last active tab
                    if let firstTab = cachedOrderedTabs.first {
                        selectedTab = firstTab
                        onTabSelected?(firstTab)
                    }
                }
                
                // Normalize tab sort indices
                normalizeTabSortIndices()
            }
        }
        .onChange(of: selectedTab) { _, newTab in
            // Save the selected tab to the session whenever it changes
            // Defer all state modifications to avoid "Modifying state during view update"
            if let tab = newTab {
                DispatchQueue.main.async {
                    session.setLastActiveTab(tab)
                    // Reset search query when switching tabs
                    searchQuery = ""
                    // Save the model context
                    try? modelContext.save()
                }
            }
        }
    }
    
    private var tabBarView: some View {
        HStack(spacing: 0) {
            // Left scroll button
            scrollButton(direction: .left)
            
            // Tab scroll view with ScrollViewReader
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: -12) { // Smaller negative spacing for subtle curves
                        ForEach(Array(getOrderedTabs().enumerated()), id: \.element.id) { index, tab in
                            tabButton(for: tab, at: index)
                                .padding(.leading, index == 0 ? 0 : 6) // No left padding for first tab
                                .padding(.trailing, 6) // Keep right padding for curves
                                .zIndex(selectedTab == tab ? 1 : 0) // Selected tab appears above others
                                .opacity(draggedTab == tab ? 0.3 : 1.0) // Make original tab semi-transparent when dragging
                                .overlay(
                                    // Drop indicator - only show when target is different from original
                                    draggedOverIndex == index && draggedTab != nil && draggedOverIndex != dragStartIndex ?
                                    Rectangle()
                                        .fill(Color.blue)
                                        .frame(width: 2, height: 26)
                                        .frame(maxHeight: .infinity)
                                        .position(x: 6, y: 18) // Position at left edge of tab, centered vertically
                                    : nil
                                )
                                .id("tab_\(index)") // Add ID for scrollTo functionality
                        }
                        addTabButton
                            .id("add_tab_button")
                    }
                    .background(
                        GeometryReader { contentGeometry in
                            Color.clear
                                .preference(key: ScrollOffsetPreferenceKey.self, value: contentGeometry.frame(in: .named("scroll")).minX)
                                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                                    // Defer to avoid modifying state during view update
                                    DispatchQueue.main.async {
                                        scrollOffset = -value
                                        updateScrollButtonStatesFromOffset()
                                    }
                                }
                                .onAppear {
                                    DispatchQueue.main.async {
                                        scrollViewContentSize = contentGeometry.size
                                        updateScrollButtonStatesFromOffset()
                                    }
                                }
                                .onChange(of: contentGeometry.size) { _, newSize in
                                    DispatchQueue.main.async {
                                        scrollViewContentSize = newSize
                                        updateScrollButtonStatesFromOffset()
                                    }
                                }
                        }
                    )
                }
                .frame(height: 32) // Fixed height for the tab bar
                .coordinateSpace(name: "scroll")
                .background(
                    GeometryReader { geometry in
                        Color.clear
                            .onAppear {
                                DispatchQueue.main.async {
                                    scrollViewVisibleSize = geometry.size
                                    updateScrollButtonStatesFromOffset()
                                }
                            }
                            .onChange(of: geometry.size) { _, newSize in
                                DispatchQueue.main.async {
                                    scrollViewVisibleSize = newSize
                                    updateScrollButtonStatesFromOffset()
                                }
                            }
                    }
                )
                .onChange(of: scrollToIndex) { _, newIndex in
                    if let index = newIndex {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo("tab_\(index)", anchor: scrollAnchor)
                        }
                        // Defer state reset to avoid modifying state during view update
                        DispatchQueue.main.async {
                            scrollToIndex = nil
                        }
                    }
                }
            }
            
            // Right scroll button
            scrollButton(direction: .right)
        }
        .padding(.top, 8)
    }
    

    
    private var ghostTabOverlay: some View {
        Group {
            if let draggedTab = draggedTab {
                ghostTabView(for: draggedTab)
                    .position(ghostTabPosition)
                    .zIndex(1000)
                    .allowsHitTesting(false)
            }
        }
    }
    
    private func ghostTabView(for tab: Tab) -> some View {
        HStack(spacing: 6) {
            TabIconView(tab: tab)
                .padding(.leading, 8)
            
            // Speaker icon before title when audio is playing
            TabAudioIndicator(tab: tab)
            
            Text((tab.title.isEmpty ? tab.url : tab.title) ?? "")
                .lineLimit(1)
                .padding(.vertical, 8)
                .frame(width: computedTabTitleWidth, alignment: .leading)
                .foregroundColor(Color("Primary"))
            
            closeTabButton(for: tab)
        }
        .background(
            TabShape(isSelected: true, isFirstTab: false) // Ghost tabs are never first tabs
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
        )
        .frame(width: computedTabFullWidth, height: 32)
        .scaleEffect(1.05) // Slightly larger to show it's being dragged
        .opacity(0.9)
    }
    
    private func tabButton(for tab: Tab, at index: Int) -> some View {
        Button(action: {
            // Skip if already selected for instant response
            guard selectedTab?.id != tab.id else { return }
            
            // Immediately update selection without animation for snappy feel
            selectedTab = tab
            onTabSelected?(tab)
            
            // Defer scroll position update to not block the tab switch
            DispatchQueue.main.async {
                updateScrollPositionForTab(at: index)
            }
        }) {
            HStack(spacing: 6) {
                TabIconView(tab: tab)
                    .padding(.leading, 8)
                
                // Speaker icon before title when audio is playing
                TabAudioIndicator(tab: tab)
                
                Text((tab.title.isEmpty ? tab.url : tab.title) ?? "")
                    .lineLimit(1)
                    .padding(.vertical, 8)
                    .frame(width: computedTabTitleWidth, alignment: .leading)
                    .foregroundColor(Color("Primary"))
                
                closeTabButton(for: tab)
            }
            .background(
                Group {
                    if selectedTab == tab {
                        TabShape(isSelected: true, isFirstTab: index == 0)
                            .fill(.regularMaterial)
                    } else {
                        TabShape(isSelected: false, isFirstTab: index == 0)
                            .fill(Color.black.opacity(0.2))
                    }
                }
            )
            .animation(.easeInOut(duration: 0.15), value: computedTabTitleWidth)

        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(coordinateSpace: .named("sessionView"))
                .onChanged { value in
                    if draggedTab == nil {
                        draggedTab = tab
                        dragStartIndex = index
                        // Set initial ghost position centered on the tab
                        ghostTabPosition = CGPoint(
                            x: value.startLocation.x,
                            y: value.startLocation.y
                        )
                    }
                    
                    // Update ghost tab position to follow cursor exactly
                    ghostTabPosition = CGPoint(
                        x: value.location.x,
                        y: value.location.y - 16   // Center vertically (tab height 32 / 2)
                    )
                    
                    dragOffset = value.translation
                    
                    // More conservative drag calculation with better bounds checking
                    let tabWidth: CGFloat = computedTabFullWidth
                    let dragDistance = value.translation.width
                    guard let originalIndex = dragStartIndex else { return }
                    
                    // Only update target index if drag distance is significant enough
                    // This prevents accidental reordering from small movements
                    let minimumDragDistance: CGFloat = 50
                    
                    if abs(dragDistance) < minimumDragDistance {
                        draggedOverIndex = originalIndex
                        return
                    }
                    
                    // Calculate target index based on drag distance with better bounds checking
                    var newIndex: Int
                    if dragDistance < 0 {
                        // Dragging left - be more conservative
                        let steps = Int(abs(dragDistance) / tabWidth)
                        newIndex = max(0, originalIndex - steps)
                    } else {
                        // Dragging right - be more conservative
                        let steps = Int(dragDistance / tabWidth)
                        newIndex = min(getOrderedTabs().count - 1, originalIndex + steps)
                    }
                    
                    // Ensure the new index is valid and different from original
                    if newIndex >= 0 && newIndex < getOrderedTabs().count {
                        draggedOverIndex = newIndex
                    } else {
                        draggedOverIndex = originalIndex
                    }
                }
                .onEnded { value in
                    guard let draggedTab = draggedTab,
                          let startIndex = dragStartIndex,
                          let targetIndex = draggedOverIndex else {
                        resetDragState()
                        return
                    }
                    
                    // Only move if the indices are different and both are valid
                    let ordered = getOrderedTabs()
                    if targetIndex != startIndex &&
                       startIndex >= 0 && startIndex < ordered.count &&
                       targetIndex >= 0 && targetIndex < ordered.count &&
                       ordered[startIndex].id == draggedTab.id {
                        moveTab(from: startIndex, to: targetIndex)
                    }
                    
                    resetDragState()
                }
        )
    }
    
    private func closeTabButton(for tab: Tab) -> some View {
        Button(action: {
            closeTab(tab)
        }) {
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
                .padding(.trailing, 8)
                .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
    
    private var addTabButton: some View {
        Button(action: addTab) {
            HStack {
                Image(systemName: "plus")
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
            .background(.clear)
        }
        .buttonStyle(.plain)
        .padding(.leading, 12) // Moderate spacing for small curves
    }
    
    // Scroll direction enum
    private enum ScrollDirection {
        case left, right
    }
    
    // Scroll button implementation
    private func scrollButton(direction: ScrollDirection) -> some View {
        let shouldShow = shouldShowScrollButton(direction: direction)
        
        return Group {
            if shouldShow {
                Button(action: {
                    scrollTabs(direction: direction)
                }) {
                    Image(systemName: direction == .left ? "chevron.left" : "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color("Primary"))
                        .frame(width: 24, height: 28)
                        .background(Color("Background").opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .padding(direction == .left ? .trailing : .leading, 4)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale))
            }
        }
    }
    
    // Check if scroll button should be visible
    private func shouldShowScrollButton(direction: ScrollDirection) -> Bool {
        switch direction {
        case .left:
            return canScrollLeft
        case .right:
            return canScrollRight
        }
    }
    
    // Update scroll button visibility based on actual scroll position
    private func updateScrollButtonStatesFromOffset() {
        let contentWidth = scrollViewContentSize.width
        let visibleWidth = scrollViewVisibleSize.width
        
        // If content fits entirely in the visible area, hide both buttons
        guard contentWidth > visibleWidth else {
            canScrollLeft = false
            canScrollRight = false
            return
        }
        
        // Left button: show if we're scrolled to the right (offset > 0)
        canScrollLeft = scrollOffset > 5 // Small threshold to account for floating point precision
        
        // Right button: show if there's more content to the right
        let maxScrollOffset = contentWidth - visibleWidth
        canScrollRight = scrollOffset < (maxScrollOffset - 5) // Small threshold
    }
    
    // Legacy function for backward compatibility - now delegates to offset-based function
    private func updateScrollButtonStates() {
        updateScrollButtonStatesFromOffset()
    }
    
    // Scroll tabs function - now scrolls by a fixed amount rather than by tab index
    private func scrollTabs(direction: ScrollDirection) {
        let tabCount = getOrderedTabs().count
        guard tabCount > 0 else { return }
        
        // Calculate which tab to scroll to based on direction
        let scrollDistance: CGFloat = 200 // Approximate width of one tab
        let targetOffset: CGFloat
        
        switch direction {
        case .left:
            targetOffset = max(0, scrollOffset - scrollDistance)
        case .right:
            let maxOffset = scrollViewContentSize.width - scrollViewVisibleSize.width
            targetOffset = min(maxOffset, scrollOffset + scrollDistance)
        }
        
        // Find the closest tab to the target offset and scroll to it
        let tabs = getOrderedTabs()
        let tabWidth: CGFloat = 200 // Approximate tab width
        let targetTabIndex = Int(targetOffset / tabWidth)
        let clampedIndex = max(0, min(tabs.count - 1, targetTabIndex))
        
        scrollAnchor = .leading
        scrollToIndex = clampedIndex
    }
    
    // Update scroll position when a tab is selected
    private func updateScrollPositionForTab(at index: Int) {
        // Scroll to make the selected tab visible
        scrollAnchor = .center
        scrollToIndex = index
        // Button states will be updated automatically via the scroll offset preference
    }
    
    private var tabContentView: some View {
        ZStack {
            let orderedTabs = getOrderedTabs()
            let activeTab = selectedTab ?? orderedTabs.first
            
            if orderedTabs.isEmpty {
                Text("No tabs in this session")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Use ZStack with opacity to keep tabs alive and avoid recreation
                // This dramatically improves tab switching performance
                ForEach(orderedTabs, id: \.id) { tab in
                    let isActiveTab = activeTab?.id == tab.id
                    TabView(
                        tab: tab,
                        session: session,
                        isActive: isActiveTab,
                        searchQuery: searchQueryBinding(for: tab),
                        onTabCreated: { newTab in
                            // Background tab creation - don't auto-select for "Open in New Tab" scenarios
                        },
                        onInAppLinkTapped: { url in
                            handleInAppURL(url)
                        }
                    )
                    .clipShape(tabCornerShape(for: tab))
                    .opacity(isActiveTab ? 1 : 0)
                    .zIndex(isActiveTab ? 1 : 0)
                    .allowsHitTesting(isActiveTab)
                }
            }
        }
    }
    
    // Create a binding that returns the shared searchQuery only for the active tab
    private func searchQueryBinding(for tab: Tab) -> Binding<String> {
        Binding(
            get: { selectedTab?.id == tab.id ? searchQuery : "" },
            set: { newValue in
                if selectedTab?.id == tab.id {
                    searchQuery = newValue
                }
            }
        )
    }
    
    private func tabCornerShape(for tab: Tab) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            cornerRadii: .init(
                topLeading: getOrderedTabs().first == tab ? 0 : 5,
                bottomLeading: 5,
                bottomTrailing: 5,
                topTrailing: 5
            )
        )
    }

    private func addTab() {
        let newTab = SessionManager.createTab(
            query: "",
            tabType: .web,
            modelContext: modelContext
        )
        newTab.sortIndex = nextSortIndex()
        session.tabs.append(newTab)
        selectedTab = newTab
        
        // Reset searchQuery for new tabs to show blank page
        searchQuery = ""
        
        onTabSelected?(newTab)
    }

    private func resetDragState() {
        withAnimation(.easeInOut(duration: 0.3)) {
            draggedTab = nil
            dragOffset = .zero
            draggedOverIndex = nil
            dragStartIndex = nil
            ghostTabPosition = .zero
        }
    }
    
    private func moveTab(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0,
              sourceIndex < session.tabs.count,
              destinationIndex >= 0,
              destinationIndex < session.tabs.count else {
            return
        }
        
        let ordered = getOrderedTabs()
        var reordered = ordered
        let moved = reordered.remove(at: sourceIndex)
        var insertIndex = destinationIndex
        if destinationIndex > sourceIndex {
            insertIndex -= 1
        }
        insertIndex = max(0, min(reordered.count, insertIndex))
        reordered.insert(moved, at: insertIndex)

        withAnimation(.easeInOut(duration: 0.3)) {
            for (i, tab) in reordered.enumerated() {
                tab.sortIndex = i
            }
        }

        try? modelContext.save()
    }
    
    private func closeTab(_ tab: Tab) {
        if let index = session.tabs.firstIndex(where: { $0.id == tab.id }) {
            // Clean up audio state for this tab
            if let tabUUID = tab.uuid {
                AudioStateManager.shared.removeTab(tabUUID: tabUUID)
            }
            
            // Don't allow closing the last tab - create a new blank tab instead
            if session.tabs.count == 1 {
                // Replace the current tab with a blank one
                let blankTab = Tab(
                    url: nil,
                    initialQuery: nil,
                    title: "New Tab",
                    timestamp: Date(),
                    type: .web
                )
                blankTab.sortIndex = 0
                
                // Remove cached webview for the old tab
                WebViewCache.shared.remove(for: tab)
                
                // Proactively tear down the webview for the old tab before replacing
                if let webView = WebViewCache.shared.existingWebView(for: tab) {
                    WebKitEnvironment.shared.stopAndTearDown(webView: webView)
                }
                // Remove cached webview for the old tab
                WebViewCache.shared.remove(for: tab)

                // Replace the tab
                session.tabs[0] = blankTab
                selectedTab = blankTab
                onTabSelected?(blankTab)
                
                // Save context
                try? modelContext.save()
            } else {
                // Normal case: remove the tab
                session.tabs.remove(at: index)
                // Proactively tear down the webview before removing cache entry
                if let webView = WebViewCache.shared.existingWebView(for: tab) {
                    WebKitEnvironment.shared.stopAndTearDown(webView: webView)
                }
                // Remove cached webview so memory can be reclaimed
                WebViewCache.shared.remove(for: tab)
                if selectedTab == tab {
                    selectedTab = getOrderedTabs().first
                    if let newSelectedTab = selectedTab {
                        onTabSelected?(newSelectedTab)
                    }
                }
                normalizeTabSortIndices()
                try? modelContext.save()
            }
        }
    }
    
    private func handleInAppURL(_ url: URL) {
        print("SessionView: Handling in-app URL: \(url)")
        guard url.scheme == "slate" else { return }
        print("SessionView: URL scheme is slate: \(url.scheme) and host is \(url.host)")
        
        // Parse slate://product/q=query format
        if url.host == "product" {
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            print("SessionView: Components: \(components)")
            if let queryItems = components?.queryItems,
               let queryParam = queryItems.first(where: { $0.name == "q" }),
               let query = queryParam.value {
                
                // Create a new shopping tab with the query in the current session
                print("SessionView: Creating shopping tab with query: \(query)")
                createShoppingTab(query: query)
            }
        }
    }
    
    private func createShoppingTab(query: String) {
        withAnimation {
            let newTab = SessionManager.createTab(
                query: query,
                tabType: .shopping,
                modelContext: modelContext
            )
            
            // Add the new tab to the current session
            newTab.sortIndex = nextSortIndex()
            session.tabs.append(newTab)
            
            // Select the new tab
            selectedTab = newTab
            onTabSelected?(newTab)
            
            // Save the model context
            try? modelContext.save()
        }
    }

    // MARK: - Ordering helpers
    
    /// Updates the cached ordered tabs if needed - call this when tabs change
    private func updateCachedOrderedTabs() {
        let newHash = computeTabsHash()
        if newHash != lastTabsHash || cachedOrderedTabs.isEmpty {
            cachedOrderedTabs = session.tabs.sorted { lhs, rhs in
                if lhs.sortIndex == rhs.sortIndex {
                    return lhs.timestamp < rhs.timestamp
                }
                return lhs.sortIndex < rhs.sortIndex
            }
            lastTabsHash = newHash
        }
    }
    
    /// Compute a simple hash of tabs for change detection
    private func computeTabsHash() -> Int {
        var hasher = Hasher()
        hasher.combine(session.tabs.count)
        for tab in session.tabs {
            hasher.combine(tab.id)
            hasher.combine(tab.sortIndex)
        }
        return hasher.finalize()
    }
    
    private func getOrderedTabs() -> [Tab] {
        // Use cached version if available and valid
        if !cachedOrderedTabs.isEmpty && computeTabsHash() == lastTabsHash {
            return cachedOrderedTabs
        }
        // If cache is invalid, compute fresh without modifying state
        // (State updates happen in lifecycle callbacks, not during body computation)
        return session.tabs.sorted { lhs, rhs in
            if lhs.sortIndex == rhs.sortIndex {
                return lhs.timestamp < rhs.timestamp
            }
            return lhs.sortIndex < rhs.sortIndex
        }
    }

    private func nextSortIndex() -> Int {
        let currentMax = session.tabs.map { $0.sortIndex }.max() ?? -1
        return currentMax + 1
    }

    private func normalizeTabSortIndices() {
        let ordered = session.tabs.sorted { ($0.sortIndex, $0.timestamp) < ($1.sortIndex, $1.timestamp) }
        var needsSave = false
        for (i, tab) in ordered.enumerated() {
            if tab.sortIndex != i {
                tab.sortIndex = i
                needsSave = true
            }
        }
        // Only save if something changed, and do it async to not block UI
        if needsSave {
            Task { @MainActor in
                try? modelContext.save()
            }
        }
    }
} 
