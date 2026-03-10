//
//  SidebarView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/9/25.
//

import SwiftUI
import SwiftData
import WebKit

// Custom triangle shape for tooltip arrow
struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct SidebarView: View {
    @Environment(\.modelContext) private var modelContext
    
    // Query all non-archived sessions, then filter in computed properties
    @Query(filter: #Predicate<Session> { $0.isArchived == false }, sort: \Session.createdAt) private var allActiveSessions: [Session]
    
    // Computed filtered lists
    private var favoriteSessions: [Session] {
        allActiveSessions.filter { $0.isFavorite }
    }
    
    private var pinnedSessions: [Session] {
        allActiveSessions.filter { $0.isPinned && !$0.isFavorite }
    }
    
    private var sessions: [Session] {
        allActiveSessions.filter { !$0.isPinned && !$0.isFavorite }
    }
    
    // Split favorites into rows of max 4
    private var favoriteRows: [[Session]] {
        stride(from: 0, to: favoriteSessions.count, by: 4).map {
            Array(favoriteSessions[$0..<min($0 + 4, favoriteSessions.count)])
        }
    }
    
    @Binding var selectedSession: Session?
    @Binding var showArchivedSessions: Bool
    
    // Utility bar state
    @State private var selectedUtilityTab: UtilityTab = .none
    
    // New session button hover state
    @State private var isNewSessionHovering = false
    
    // Downloads manager for progress indicator
    @ObservedObject private var downloadsManager = DownloadsManager.shared
    
    enum UtilityTab: String, CaseIterable {
        case none = "none"
        case archives = "archives"
        case downloads = "downloads"
        
        var displayName: String {
            switch self {
            case .none: return ""
            case .archives: return "Archives"
            case .downloads: return "Downloads"
            }
        }
        
        var icon: String {
            switch self {
            case .none: return ""
            case .archives: return "archivebox.fill"
            case .downloads: return "arrow.down.circle.fill"
            }
        }
    }
    
    // Drag and drop state
    @State private var draggedSession: Session?
    @State private var dragOffset: CGSize = .zero
    @State private var draggedIndex: Int?
    @State private var insertionIndex: Int?
    @State private var ghostPosition: CGPoint = .zero
    @State private var initialGhostPosition: CGPoint = .zero
    
    // Pinned sessions drag state
    @State private var isDraggingOverPinned: Bool = false
    @State private var isDraggingOverUnpinned: Bool = false
    @State private var pinnedInsertionIndex: Int?
    @State private var draggedFromPinned: Bool = false
    @State private var draggedFromUnpinned: Bool = false
    
    // Favorite sessions drag state
    @State private var isDraggingOverFavorites: Bool = false
    @State private var favoriteInsertionIndex: Int?
    @State private var draggedFromFavorites: Bool = false
    @State private var draggedFavoriteIndex: Int?
    
    // Section-specific drag tracking
    @State private var draggedPinnedIndex: Int?
    @State private var draggedUnpinnedIndex: Int?
    
    // Renaming state
    @State private var shouldFinishRenaming = false

    
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Main sessions list
                MainSidebarView
                    .offset(x: selectedUtilityTab != .none ? -280 : 0)
                    .animation(.easeInOut(duration: 0.3), value: selectedUtilityTab)
                
                // Utility views (slides in from right)
                if selectedUtilityTab == .archives {
                    ArchivedSessionsView(
                        onRestore: restoreSession,
                        onBack: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                selectedUtilityTab = .none
                                showArchivedSessions = false
                            }
                        }
                    )
                    .offset(x: selectedUtilityTab == .archives ? 0 : 280)
                    .animation(.easeInOut(duration: 0.3), value: selectedUtilityTab)
                }
                
                if selectedUtilityTab == .downloads {
                    DownloadsView(onBack: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            selectedUtilityTab = .none
                        }
                    })
                    .offset(x: selectedUtilityTab == .downloads ? 0 : 280)
                    .animation(.easeInOut(duration: 0.3), value: selectedUtilityTab)
                }
                
                // Ghost view overlay
                if let draggedSession = draggedSession, ghostPosition != .zero {
                    ghostView(for: draggedSession)
                        .position(ghostPosition)
                        .zIndex(1000)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
            .coordinateSpace(name: "sidebarView")
            
            UtilityBarView
        }
        .onReceive(NotificationCenter.default.publisher(for: .downloadStarted)) { _ in
            // Automatically switch to downloads view when a download starts
            withAnimation(.easeInOut(duration: 0.3)) {
                selectedUtilityTab = .downloads
                showArchivedSessions = false
            }
        }
    }

    private var MainSidebarView: some View {
        ZStack {
            // Background to capture taps
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    shouldFinishRenaming.toggle()
                }
            
            VStack(spacing: 0) {
                FavoritesListView
                PinnedSessionsListView
                SessionsListView
            }
        }
    }
    
    private var FavoritesListView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            //FavoritesHeaderView
            
            // Content
            VStack(spacing: 0) {
                if favoriteSessions.isEmpty {
                    FavoritesEmptyStateView
                } else {
                    FavoritesGridView
                }
            }
            .frame(maxWidth: .infinity)
            // .background(
            //     RoundedRectangle(cornerRadius: 12)
            //         .fill(.thinMaterial)
            //         .overlay(
            //             RoundedRectangle(cornerRadius: 12)
            //                 .stroke(isDraggingOverFavorites ? Color.yellow.opacity(0.6) : Color.clear, lineWidth: 2)
            //         )
            // )
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .background(Color.clear)
            .zIndex(2)
        }
    }
    
    private var FavoritesHeaderView: some View {
        HStack {
            Image(systemName: "star.fill")
                .foregroundColor(Color.yellow)
                .font(.system(size: 10))
            Text("Favorites")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(Color("Secondary"))
                .kerning(0.2)
                .allowsTightening(false)
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color("Secondary").opacity(0.3))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var FavoritesEmptyStateView: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color.yellow.opacity(0.15),
                                Color.orange.opacity(0.08)
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 32, height: 32)
                
                Image(systemName: "star.fill")
                    .foregroundColor(Color.yellow.opacity(0.7))
                    .font(.system(size: 14, weight: .medium))
            }
            
            Text("Drag sessions here or right-click to favorite")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(Color("Secondary"))
                .kerning(0.1)
                .lineSpacing(1)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
    }
    
    private var FavoritesGridView: some View {
        VStack(spacing: 6) {
            ForEach(Array(favoriteRows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { colIndex, session in
                        let globalIndex = rowIndex * 4 + colIndex
                        
                        HStack(spacing: 0) {
                            // Show insertion line on left if this is the insertion point
                            if favoriteInsertionIndex == globalIndex {
                                favoriteInsertionLine
                            }
                            
                            favoriteTile(session: session, rowIndex: rowIndex, colIndex: colIndex)
                                .padding(.horizontal, 3)
                            
                            // Show insertion line on right if inserting at end of this row
                            if favoriteInsertionIndex == globalIndex + 1 && colIndex == row.count - 1 {
                                favoriteInsertionLine
                            }
                        }
                    }
                }
            }
        }
    }
    
    private var favoriteInsertionLine: some View {
        Rectangle()
            .fill(Color.blue)
            .frame(width: 3, height: 36)
            .cornerRadius(1.5)
            .opacity(0.8)
            .animation(.easeOut(duration: 0.15), value: favoriteInsertionIndex)
    }
    
    private func favoriteTile(session: Session, rowIndex: Int, colIndex: Int) -> some View {
        let globalIndex = rowIndex * 4 + colIndex
        
        return FavoriteTileView(
            session: session,
            isSelected: selectedSession?.id == session.id,
            isDragged: draggedSession?.id == session.id,
            onTap: {
                // Skip if already selected for instant response
                guard selectedSession?.id != session.id else { return }
                selectedSession = session
                // Defer non-critical updates to avoid blocking the UI
                Task { @MainActor in
                    session.updateLastAccessed()
                    try? modelContext.save()
                }
            },
            onRemoveFromFavorites: {
                withAnimation {
                    session.unfavorite()
                    try? modelContext.save()
                }
            },
            onMoveLeft: {
                withAnimation {
                    if globalIndex > 0 {
                        moveFavoriteSession(from: globalIndex, to: globalIndex - 1)
                    }
                }
            },
            onMoveRight: {
                withAnimation {
                    if globalIndex < favoriteSessions.count - 1 {
                        moveFavoriteSession(from: globalIndex, to: globalIndex + 1)
                    }
                }
            },
            onArchive: {
                deleteSession(session)
            },
            onDragChanged: { value in
                handleFavoriteDragChanged(value: value, session: session, globalIndex: globalIndex)
            },
            onDragEnded: { value in
                handleFavoriteDragEnded(value: value, session: session)
            }
        )
    }
    
    private func handleFavoriteDragChanged(value: DragGesture.Value, session: Session, globalIndex: Int) {
        if draggedSession == nil {
            draggedSession = session
            draggedFavoriteIndex = globalIndex
            draggedFromFavorites = true
            draggedFromPinned = false
            draggedFromUnpinned = false
        }
        
        ghostPosition = CGPoint(
            x: value.location.x,
            y: value.location.y - 18
        )
        
        let draggedBelowFavorites = value.translation.height > 80
        
        if !draggedBelowFavorites {
            let tileWidth: CGFloat = 60
            let rowHeight: CGFloat = 42
            
            let originalIndex = draggedFavoriteIndex ?? globalIndex
            let originalRow = originalIndex / 4
            let originalCol = originalIndex % 4
            
            let colOffset = Int(round(value.translation.width / tileWidth))
            let rowOffset = Int(round(value.translation.height / rowHeight))
            
            let newRow = max(0, originalRow + rowOffset)
            let newCol = max(0, min(3, originalCol + colOffset))
            var newIndex = newRow * 4 + newCol
            newIndex = max(0, min(favoriteSessions.count - 1, newIndex))
            
            favoriteInsertionIndex = (newIndex != originalIndex) ? newIndex : nil
            pinnedInsertionIndex = nil
            insertionIndex = nil
            isDraggingOverPinned = false
            isDraggingOverUnpinned = false
        } else {
            favoriteInsertionIndex = nil
            isDraggingOverPinned = value.translation.height < 180
            isDraggingOverUnpinned = value.translation.height >= 180
        }
    }
    
    private func handleFavoriteDragEnded(value: DragGesture.Value, session: Session) {
        let draggedBelowFavorites = value.translation.height > 80
        
        if !draggedBelowFavorites {
            if let fromIndex = draggedFavoriteIndex, let toIndex = favoriteInsertionIndex, fromIndex != toIndex {
                withAnimation(.easeOut(duration: 0.25)) {
                    moveFavoriteSession(from: fromIndex, to: toIndex)
                }
            }
        } else {
            withAnimation {
                session.unfavorite()
                if isDraggingOverPinned {
                    session.pin()
                }
                try? modelContext.save()
            }
        }
        
        withAnimation(.easeOut(duration: 0.2)) {
            resetDragState()
        }
    }
    
    private var verticalInsertionLine: some View {
        Rectangle()
            .fill(Color.blue)
            .frame(width: 2, height: 32)
            .padding(.vertical, 4)
            .opacity(0.8)
            .animation(.easeOut(duration: 0.1), value: favoriteInsertionIndex)
    }

    private var PinnedSessionsListView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "pin.fill")
                    .foregroundColor(Color("Secondary"))
                    .font(.system(size: 10))
                Text("Pinned Sessions")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(Color("Secondary"))
                    .kerning(0.2)
                    .allowsTightening(false)
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(Color("Secondary").opacity(0.3))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            VStack(spacing: 0) {
                VStack(spacing: 5) {
                    if pinnedSessions.isEmpty {
                        // Beautiful empty state for pinned sessions
                        HStack(spacing: 12) {
                            // Icon with subtle gradient background
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color.blue.opacity(0.1),
                                                Color.purple.opacity(0.05)
                                            ]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 32, height: 32)
                                
                                Image(systemName: "pin.fill")
                                    .foregroundColor(Color("Secondary"))
                                    .font(.system(size: 14, weight: .medium))
                            }
                            
                            VStack(spacing: 4) {
                                Text("Drag any session here to pin it")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundColor(Color("Secondary"))
                                    .kerning(0.1)
                                    .lineSpacing(1)
                            }
                            .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    } else {
                        ForEach(Array(pinnedSessions.enumerated()), id: \.element.id) { index, session in
                            VStack(spacing: 0) {
                                // Show insertion line above if needed
                                if pinnedInsertionIndex == index {
                                    insertionLine
                                }
                                
                                sessionRow(session: session, index: index, isPinned: true)
                                
                                // Show insertion line at the end if needed
                                if pinnedInsertionIndex == pinnedSessions.count && index == pinnedSessions.count - 1 {
                                    insertionLine
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.thinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isDraggingOverPinned ? Color.blue.opacity(0.6) : Color.clear, lineWidth: 2)
                    )
            )
            .padding(.horizontal, 8)
            .background(Color.clear)
            .zIndex(1)
        }
    }

    private var SessionsListView: some View {

        var NewSessionButton: some View {
            Button(action: createNewSession) {
                HStack(alignment: .center) {
                    Image(systemName: "plus")
                        .foregroundColor(.blue)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .padding(.leading, 10)
                    
                    Text("New Session")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .padding(.leading, 6)
                    
                    // Text("CMD + T")
                    //     .font(.system(size: 10, weight: .medium, design: .rounded))
                    //     .foregroundColor(.gray)
                    //     .padding(.leading, 6)
                    //     .alignmentGuide(.firstTextBaseline) { d in d[.firstTextBaseline] }
                    
                    Spacer()
                }
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isNewSessionHovering ? Color.black.opacity(0.1) : .clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isNewSessionHovering = hovering
            }
        }
        // Sessions header with separator
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Sessions")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(Color("Secondary"))
                    .kerning(0.2)
                    .allowsTightening(false)
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(Color("Secondary").opacity(0.3))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        NewSessionButton
                        ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                            VStack(spacing: 0) {
                                // Show insertion line above if needed
                                if insertionIndex == index {
                                    insertionLine
                                }
                                
                                sessionRow(session: session, index: index, isPinned: false)
                                
                                // Show insertion line at the end if needed
                                if insertionIndex == sessions.count && index == sessions.count - 1 {
                                    insertionLine
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                }
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.thinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isDraggingOverUnpinned ? Color.orange.opacity(0.6) : Color.clear, lineWidth: 2)
                    )
            )
            .padding(.horizontal, 8)
            .background(Color.clear)
            .zIndex(1)
        }
    }

    @State private var hoveredButton: UtilityTab? = nil
    
    private var UtilityBarView: some View {
        HStack(spacing: 8) {
            // Archives tab
            Button(action: {
                withAnimation(.easeInOut(duration: 0.3)) {
                    selectedUtilityTab = selectedUtilityTab == .archives ? .none : .archives
                    showArchivedSessions = selectedUtilityTab == .archives
                }
            }) {
                Image(systemName: UtilityTab.archives.icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(selectedUtilityTab == .archives ? .blue : Color("Secondary"))
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(selectedUtilityTab == .archives ? Color.blue.opacity(0.1) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isHovering in
                hoveredButton = isHovering ? .archives : nil
            }
            .overlay(
                // Custom tooltip
                Group {
                    if hoveredButton == .archives {
                        VStack(spacing: 0) {
                            Text(UtilityTab.archives.displayName)
                                .font(.system(size: 12, weight: .regular, design: .rounded))
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.black.opacity(0.8))
                                )
                                .foregroundColor(.white)
                            
                            // Tooltip arrow/notch pointing down
                            Triangle()
                                .fill(Color.black.opacity(0.8))
                                .frame(width: 8, height: 4)
                        }
                        .offset(y: -35)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        .zIndex(1000)
                    }
                }
            )
            
            // Downloads tab
            Button(action: {
                withAnimation(.easeInOut(duration: 0.3)) {
                    selectedUtilityTab = selectedUtilityTab == .downloads ? .none : .downloads
                    showArchivedSessions = false // Ensure archives is hidden when downloads is shown
                }
            }) {
                ZStack {
                    Image(systemName: UtilityTab.downloads.icon)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(selectedUtilityTab == .downloads ? .blue : Color("Secondary"))
                        .padding(6)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(selectedUtilityTab == .downloads ? Color.blue.opacity(0.1) : Color.clear)
                        )
                    
                    // Progress indicator overlay when downloads are active - centered on the icon
                    if downloadsManager.hasActiveDownloads {
                        Circle()
                            .stroke(Color.blue.opacity(0.3), lineWidth: 1.5)
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .trim(from: 0, to: downloadsManager.overallProgress)
                                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                                    .frame(width: 22, height: 22)
                                    .rotationEffect(.degrees(-90)) // Start from top
                                    .animation(.easeInOut(duration: 0.3), value: downloadsManager.overallProgress)
                            )
                            .padding(.leading, -2)
                    }
                }
            }
            .buttonStyle(.plain)
            .onHover { isHovering in
                hoveredButton = isHovering ? .downloads : nil
            }
            .overlay(
                // Custom tooltip
                Group {
                    if hoveredButton == .downloads {
                        VStack(spacing: 0) {
                            Text(UtilityTab.downloads.displayName)
                                .font(.system(size: 12, weight: .regular, design: .rounded))
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.black.opacity(0.8))
                                )
                                .foregroundColor(.white)
                            
                            // Tooltip arrow/notch pointing down
                            Triangle()
                                .fill(Color.black.opacity(0.8))
                                .frame(width: 8, height: 4)
                        }
                        .offset(y: -35)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        .zIndex(1000)
                    }
                }
            )
            
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.clear)
    }
    
    private var insertionLine: some View {
        Rectangle()
            .fill(Color.blue)
            .frame(height: 2)
            .padding(.horizontal, 5)
            .opacity(0.8)
            .animation(.easeOut(duration: 0.1), value: insertionIndex)
    }
    
    private func sessionRow(session: Session, index: Int, isPinned: Bool = false) -> some View {
        SessionRowView(
            session: session,
            isPinned: isPinned,
            isFavorite: session.isFavorite,
            isSelected: selectedSession?.id == session.id,
            isDragged: draggedSession?.id == session.id,
            onTap: {
                // Skip if already selected for instant response
                guard selectedSession?.id != session.id else { return }
                selectedSession = session
                // Defer non-critical updates to avoid blocking the UI
                Task { @MainActor in
                    session.updateLastAccessed()
                    try? modelContext.save()
                }
            },
            onDelete: {
                deleteSession(session)
            },
            onUnpin: {
                withAnimation {
                    session.unpin()
                    try? modelContext.save()
                }
            },
            onDragChanged: { value in
                if draggedSession == nil {
                    draggedSession = session
                    if isPinned {
                        draggedPinnedIndex = index
                        draggedFromPinned = true
                        draggedFromUnpinned = false
                        draggedFromFavorites = false
                    } else {
                        draggedUnpinnedIndex = index
                        draggedFromPinned = false
                        draggedFromUnpinned = true
                        draggedFromFavorites = false
                    }
                }
                
                // Position ghost directly at cursor with slight offset
                ghostPosition = CGPoint(
                    x: value.location.x,
                    y: value.location.y - 18
                )
                
                // Calculate insertion position based on drag within current section
                let sessionHeight: CGFloat = 43 // 38 height + 5 spacing
                let dragDistance = value.translation.height
                let originalIndex = isPinned ? (draggedPinnedIndex ?? index) : (draggedUnpinnedIndex ?? index)
                
                if isPinned {
                    // Check if dragging to favorites (above pinned) or regular sessions (below pinned)
                    // Calculate dynamic threshold based on position within pinned section
                    let distanceToTopOfPinned = CGFloat(originalIndex) * sessionHeight
                    let distanceToBottomOfPinned = CGFloat(max(0, pinnedSessions.count - 1 - originalIndex)) * sessionHeight
                    
                    let draggedAbovePinnedSection = value.translation.height < -(distanceToTopOfPinned + sessionHeight)
                    let draggedBelowPinnedSection = value.translation.height > (distanceToBottomOfPinned + sessionHeight)
                    
                    if draggedAbovePinnedSection {
                        // Dragging to favorites
                        pinnedInsertionIndex = nil
                        insertionIndex = nil
                        isDraggingOverFavorites = true
                        isDraggingOverUnpinned = false
                    } else if !draggedBelowPinnedSection {
                        // Still within pinned section - handle reordering
                        var newInsertionIndex: Int
                        if dragDistance < 0 {
                            newInsertionIndex = max(0, originalIndex + Int(dragDistance / sessionHeight))
                        } else {
                            newInsertionIndex = min(pinnedSessions.count, originalIndex + Int(dragDistance / sessionHeight) + 1)
                        }
                        
                        if newInsertionIndex == originalIndex || newInsertionIndex == originalIndex + 1 {
                            pinnedInsertionIndex = nil
                        } else {
                            pinnedInsertionIndex = newInsertionIndex
                        }
                        
                        insertionIndex = nil
                        isDraggingOverUnpinned = false
                        isDraggingOverFavorites = false
                    } else {
                        // Dragged into regular sessions area
                        pinnedInsertionIndex = nil
                        isDraggingOverUnpinned = true
                        isDraggingOverFavorites = false
                    }
                } else {
                    // Check if dragging to favorites or pinned (above regular)
                    // Calculate dynamic thresholds based on position and section sizes
                    let distanceToTopOfRegular = CGFloat(originalIndex) * sessionHeight
                    let pinnedSectionHeight = max(CGFloat(pinnedSessions.count), 1) * sessionHeight
                    
                    // To reach pinned section: travel up past your position + small buffer
                    let draggedAboveRegularSection = value.translation.height < -(distanceToTopOfRegular + sessionHeight)
                    // To reach favorites: travel past your position + entire pinned section
                    let draggedToFavorites = value.translation.height < -(distanceToTopOfRegular + pinnedSectionHeight + sessionHeight * 2)
                    
                    if draggedToFavorites {
                        // Dragging to favorites
                        insertionIndex = nil
                        pinnedInsertionIndex = nil
                        isDraggingOverFavorites = true
                        isDraggingOverPinned = false
                    } else if draggedAboveRegularSection {
                        // Dragging to pinned
                        insertionIndex = nil
                        isDraggingOverPinned = true
                        isDraggingOverFavorites = false
                    } else {
                        // Still within regular section - handle reordering
                        var newInsertionIndex: Int
                        if dragDistance < 0 {
                            newInsertionIndex = max(0, originalIndex + Int(dragDistance / sessionHeight))
                        } else {
                            newInsertionIndex = min(sessions.count, originalIndex + Int(dragDistance / sessionHeight) + 1)
                        }
                        
                        if newInsertionIndex == originalIndex || newInsertionIndex == originalIndex + 1 {
                            insertionIndex = nil
                        } else {
                            insertionIndex = newInsertionIndex
                        }
                        
                        pinnedInsertionIndex = nil
                        isDraggingOverPinned = false
                        isDraggingOverFavorites = false
                    }
                }
            },
            onDragEnded: { value in
                let sessionHeight: CGFloat = 43
                
                if isPinned {
                    let originalIndex = draggedPinnedIndex ?? index
                    // Calculate dynamic thresholds based on position within pinned section
                    let distanceToTopOfPinned = CGFloat(originalIndex) * sessionHeight
                    let distanceToBottomOfPinned = CGFloat(max(0, pinnedSessions.count - 1 - originalIndex)) * sessionHeight
                    
                    let draggedAbovePinnedSection = value.translation.height < -(distanceToTopOfPinned + sessionHeight)
                    let draggedBelowPinnedSection = value.translation.height > (distanceToBottomOfPinned + sessionHeight)
                    
                    if draggedAbovePinnedSection {
                        // Add to favorites
                        withAnimation {
                            session.unpin()
                            session.favorite()
                            try? modelContext.save()
                        }
                    } else if !draggedBelowPinnedSection, let draggedIndex = draggedPinnedIndex, let targetIndex = pinnedInsertionIndex {
                        let actualTargetIndex = targetIndex > draggedIndex ? targetIndex - 1 : targetIndex
                        withAnimation(.easeOut(duration: 0.25)) {
                            movePinnedSession(from: draggedIndex, to: actualTargetIndex)
                        }
                    } else if draggedBelowPinnedSection {
                        withAnimation {
                            session.unpin()
                            try? modelContext.save()
                        }
                    }
                    
                    withAnimation(.easeOut(duration: 0.2)) {
                        resetDragState()
                    }
                } else {
                    let originalIndex = draggedUnpinnedIndex ?? index
                    // Calculate dynamic thresholds based on position and section sizes
                    let distanceToTopOfRegular = CGFloat(originalIndex) * sessionHeight
                    let pinnedSectionHeight = max(CGFloat(pinnedSessions.count), 1) * sessionHeight
                    
                    let draggedAboveRegularSection = value.translation.height < -(distanceToTopOfRegular + sessionHeight)
                    let draggedToFavorites = value.translation.height < -(distanceToTopOfRegular + pinnedSectionHeight + sessionHeight * 2)
                    
                    if draggedToFavorites {
                        // Add to favorites
                        withAnimation {
                            session.favorite()
                            try? modelContext.save()
                        }
                    } else if draggedAboveRegularSection {
                        // Pin the session
                        withAnimation {
                            session.pin()
                            try? modelContext.save()
                        }
                    } else if let draggedIndex = draggedUnpinnedIndex, let targetIndex = insertionIndex {
                        let actualTargetIndex = targetIndex > draggedIndex ? targetIndex - 1 : targetIndex
                        withAnimation(.easeOut(duration: 0.25)) {
                            moveSession(from: draggedIndex, to: actualTargetIndex)
                        }
                    }
                    
                    withAnimation(.easeOut(duration: 0.2)) {
                        resetDragState()
                    }
                }
            },
            onPin: {
                withAnimation {
                    session.pin()
                    try? modelContext.save()
                }
            },
            onFavorite: {
                withAnimation {
                    session.favorite()
                    try? modelContext.save()
                }
            },
            onUnfavorite: {
                withAnimation {
                    session.unfavorite()
                    try? modelContext.save()
                }
            },
            onMoveUp: {
                withAnimation {
                    if isPinned {
                        if index > 0 {
                            movePinnedSession(from: index, to: index - 1)
                        }
                    } else {
                        if index > 0 {
                            moveSession(from: index, to: index - 1)
                        }
                    }
                }
            },
            onMoveDown: {
                withAnimation {
                    if isPinned {
                        if index < pinnedSessions.count - 1 {
                            movePinnedSession(from: index, to: index + 1)
                        }
                    } else {
                        if index < sessions.count - 1 {
                            moveSession(from: index, to: index + 1)
                        }
                    }
                }
            },
            onArchive: {
                deleteSession(session)
            },
            onRename: { newName in
                session.name = newName
                try? modelContext.save()
            },
            shouldFinishRenaming: $shouldFinishRenaming
        )
    }
    
    // MARK: - Session Management Functions
    
    private func createNewSession() {
        withAnimation {
            // Create a new session with a blank tab
            let blankTab = Tab(
                url: nil,
                initialQuery: nil,
                title: "New Tab",
                timestamp: Date(),
                type: .web
            )
            
            let newSession = Session(
                name: "New Session",
                tabs: [blankTab],
                createdAt: Date(),
                lastAccessedAt: Date()
            )
            
            modelContext.insert(newSession)
            
            // Select the new session
            selectedSession = newSession
            
            // Save context
            try? modelContext.save()
        }
    }
    
    private func deleteSession(_ session: Session) {
        withAnimation {
            // Check if we're about to delete all sessions
            let allAvailableSessions = sessions + pinnedSessions
            let remainingSessions = allAvailableSessions.filter { $0.id != session.id }
            
            // Find the session to select after archiving
            var sessionToSelect: Session? = nil
            
            // If the session being deleted is currently selected, find a replacement
            if selectedSession?.id == session.id {
                if session.isPinned {
                    // For pinned sessions, try to select another pinned session first
                    if let otherPinnedSession = pinnedSessions.first(where: { $0.id != session.id }) {
                        sessionToSelect = otherPinnedSession
                    } else if let firstRegularSession = sessions.first {
                        sessionToSelect = firstRegularSession
                    }
                } else {
                    // For regular sessions, find next/previous in the regular sessions list
                    if let currentIndex = sessions.firstIndex(where: { $0.id == session.id }) {
                        if currentIndex + 1 < sessions.count {
                            // Select the next session
                            sessionToSelect = sessions[currentIndex + 1]
                        } else if currentIndex > 0 {
                            // Select the previous session if we're at the end
                            sessionToSelect = sessions[currentIndex - 1]
                        } else {
                            // This was the last regular session, try pinned sessions
                            sessionToSelect = pinnedSessions.first
                        }
                    }
                }
            }
            
            // Archive session with meaningful content, delete empty ones permanently
            if session.hasMeaningfulContent() {
                session.archive()
            } else {
                // Delete empty sessions permanently instead of archiving
                modelContext.delete(session)
            }
            
            // If we're about to have no sessions left, create a new blank one
            if remainingSessions.isEmpty {
                createNewSession()
                sessionToSelect = selectedSession // Use the newly created session
            } else if sessionToSelect != nil {
                // Update selection if we had a replacement
                selectedSession = sessionToSelect
            }
            
            // Save context
            try? modelContext.save()
        }
    }
    
    private func moveSession(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0, sourceIndex < sessions.count,
              destinationIndex >= 0, destinationIndex < sessions.count else {
            return
        }
        
        // Create a mutable array of sessions
        var mutableSessions = sessions
        
        // Move the session
        let movedSession = mutableSessions.remove(at: sourceIndex)
        mutableSessions.insert(movedSession, at: destinationIndex)
        
        // Update the order in the data model
        // SwiftData doesn't have a built-in ordering, so we'll use a timestamp-based approach
        let now = Date()
        for (index, session) in mutableSessions.enumerated() {
            // Use timestamp to maintain order - newer timestamps appear later
            session.createdAt = now.addingTimeInterval(TimeInterval(index))
        }
        
        // Save context
        try? modelContext.save()
    }
    
    private func restoreSession(_ session: Session) {
        withAnimation {
            session.restore()
            
            // Save context first
            try? modelContext.save()
            
            // Switch back to sessions list
            showArchivedSessions = false
            
            // Select the restored session after a brief delay to ensure UI update
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                selectedSession = session
            }
        }
    }
    
    private func handlePinDrop() -> Bool {
        guard let draggedSession = draggedSession else { return false }
        
        withAnimation {
            // If coming from unpinned sessions, pin it
            if draggedFromUnpinned {
                draggedSession.pin()
            }
            
            // If there's a specific insertion index within pinned, reorder
            if let targetIndex = pinnedInsertionIndex, draggedFromUnpinned {
                // Session is being pinned and placed at specific position
                draggedSession.pin()
                
                // Update order for pinned sessions
                let now = Date()
                var mutablePinnedSessions = pinnedSessions.filter { $0.id != draggedSession.id }
                mutablePinnedSessions.insert(draggedSession, at: min(targetIndex, mutablePinnedSessions.count))
                
                for (index, session) in mutablePinnedSessions.enumerated() {
                    session.createdAt = now.addingTimeInterval(TimeInterval(index))
                }
            } else if !draggedFromUnpinned {
                // Already pinned, just pin to ensure state
                draggedSession.pin()
            }
            
            try? modelContext.save()
        }
        
        // Reset drag state
        resetDragState()
        isDraggingOverPinned = false
        
        return true
    }
    
    private func handleUnpinDrop() -> Bool {
        guard let draggedSession = draggedSession else { return false }
        
        withAnimation {
            // If coming from pinned sessions, unpin it
            if draggedFromPinned {
                draggedSession.unpin()
            }
            
            // If there's a specific insertion index within unpinned, reorder
            if let targetIndex = insertionIndex, draggedFromPinned {
                // Session is being unpinned and placed at specific position
                draggedSession.unpin()
                
                // Update order for regular sessions
                let now = Date()
                var mutableSessions = sessions.filter { $0.id != draggedSession.id }
                mutableSessions.insert(draggedSession, at: min(targetIndex, mutableSessions.count))
                
                for (index, session) in mutableSessions.enumerated() {
                    session.createdAt = now.addingTimeInterval(TimeInterval(index))
                }
            } else if !draggedFromPinned {
                // Already unpinned, just unpin to ensure state
                draggedSession.unpin()
            }
            
            try? modelContext.save()
        }
        
        // Reset drag state
        resetDragState()
        isDraggingOverUnpinned = false
        
        return true
    }
    
    // MARK: - Helper Functions
    
    private func resetDragState() {
        draggedSession = nil
        dragOffset = .zero
        draggedIndex = nil
        insertionIndex = nil
        ghostPosition = .zero
        initialGhostPosition = .zero
        pinnedInsertionIndex = nil
        draggedFromPinned = false
        draggedFromUnpinned = false
        draggedPinnedIndex = nil
        draggedUnpinnedIndex = nil
        // Section highlight state
        isDraggingOverPinned = false
        isDraggingOverUnpinned = false
        // Favorite-related state
        favoriteInsertionIndex = nil
        draggedFromFavorites = false
        draggedFavoriteIndex = nil
        isDraggingOverFavorites = false
    }
    
    private func movePinnedSession(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0, sourceIndex < pinnedSessions.count,
              destinationIndex >= 0, destinationIndex < pinnedSessions.count else {
            return
        }
        
        // Create a mutable array of pinned sessions
        var mutablePinnedSessions = pinnedSessions
        
        // Move the session
        let movedSession = mutablePinnedSessions.remove(at: sourceIndex)
        mutablePinnedSessions.insert(movedSession, at: destinationIndex)
        
        // Update the order in the data model
        // SwiftData doesn't have a built-in ordering, so we'll use a timestamp-based approach
        let now = Date()
        for (index, session) in mutablePinnedSessions.enumerated() {
            // Use timestamp to maintain order - newer timestamps appear later
            session.createdAt = now.addingTimeInterval(TimeInterval(index))
        }
        
        // Save context
        try? modelContext.save()
    }
    
    private func moveFavoriteSession(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0, sourceIndex < favoriteSessions.count,
              destinationIndex >= 0, destinationIndex < favoriteSessions.count else {
            return
        }
        
        // Create a mutable array of favorite sessions
        var mutableFavoriteSessions = favoriteSessions
        
        // Move the session
        let movedSession = mutableFavoriteSessions.remove(at: sourceIndex)
        mutableFavoriteSessions.insert(movedSession, at: destinationIndex)
        
        // Update the order in the data model
        let now = Date()
        for (index, session) in mutableFavoriteSessions.enumerated() {
            session.createdAt = now.addingTimeInterval(TimeInterval(index))
        }
        
        // Save context
        try? modelContext.save()
    }
    
    private func ghostView(for session: Session) -> some View {
        HStack(spacing: 4) {
            SessionFaviconView(session: session, size: 16)
                .padding(.leading, 10)
            
            // Speaker icon when session is playing audio
            SessionAudioIndicator(session: session)
            
            VStack(alignment: .leading) {
                SessionTitleView(session: session)
            }
            .padding(.leading, 4)
            Spacer()
        }
        .frame(height: 38)
        .frame(width: 260) // Fixed width for ghost
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)
                .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 4)
        )
        .opacity(0.8)
        .scaleEffect(0.95)
    }
}

#Preview {
    SidebarView(
        selectedSession: .constant(nil),
        showArchivedSessions: .constant(false)
    )
    .modelContainer(for: Session.self, inMemory: true)
    .frame(width: 280, height: 800)
}

struct SessionRowView: View {
    let session: Session
    let isPinned: Bool
    let isFavorite: Bool
    let isSelected: Bool
    let isDragged: Bool
    let onTap: () -> Void
    let onDelete: () -> Void
    let onUnpin: () -> Void
    let onDragChanged: (DragGesture.Value) -> Void
    let onDragEnded: (DragGesture.Value) -> Void
    let onPin: () -> Void
    let onFavorite: () -> Void
    let onUnfavorite: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onArchive: () -> Void
    let onRename: (String) -> Void
    @Binding var shouldFinishRenaming: Bool
    
    @State private var isHovered = false
    @State private var isRenaming = false
    @State private var editedName = ""
    @FocusState private var isTextFieldFocused: Bool
    
    var body: some View {
        HStack(spacing: 4) {
            SessionFaviconView(session: session, size: 16)
                .padding(.leading, 10)
            
            // Speaker icon before title when any tab in session is playing audio
            SessionAudioIndicator(session: session)
            
            if isRenaming {
                TextField("Session Name", text: $editedName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .focused($isTextFieldFocused)
                    .onSubmit {
                        finishRenaming()
                    }
                    .onExitCommand {
                        cancelRenaming()
                    }
                    .onChange(of: isTextFieldFocused) { oldValue, newValue in
                        // When focus is lost, finish renaming
                        if !newValue && isRenaming {
                            finishRenaming()
                        }
                    }
                    .padding(.leading, 4)
            } else {
                VStack(alignment: .leading) {
                    SessionTitleView(session: session)
                }
                .padding(.leading, 4)
            }
            
            Spacer()
            if isHovered && !isRenaming {
                Button(action: {
                    onDelete()
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 10)
            }
        }
        .frame(height: 38)
        .background(
            Group {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.bar)
                        .shadow(color: Color.black.opacity(0.2), radius: 3, x: 0, y: 1)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.black.opacity(0.1))
                }
            }
        )
        .opacity(isDragged ? 0.3 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isDragged)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 2) {
            startRenaming()
        }
        .onTapGesture {
            if !isRenaming {
                onTap()
            }
        }
        .onChange(of: shouldFinishRenaming) { _, _ in
            if isRenaming {
                finishRenaming()
            }
        }
        .contextMenu {
            Button(action: {
                startRenaming()
            }) {
                Label("Rename", systemImage: "pencil")
            }
            
            Divider()
            
            Button(action: {
                if isFavorite {
                    onUnfavorite()
                } else {
                    onFavorite()
                }
            }) {
                Label(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "star.slash" : "star")
            }
            
            Button(action: {
                if isPinned {
                    onUnpin()
                } else {
                    onPin()
                }
            }) {
                Label(isPinned ? "Unpin Session" : "Pin Session", systemImage: isPinned ? "pin.slash" : "pin")
            }
            
            Button(action: {
                onMoveUp()
            }) {
                Label("Move Up", systemImage: "arrow.up")
            }
            
            Button(action: {
                onMoveDown()
            }) {
                Label("Move Down", systemImage: "arrow.down")
            }
            
            Divider()
            
            Button(action: {
                onArchive()
            }) {
                Label("Archive Session", systemImage: "archivebox")
            }
        }
        .background(
            GeometryReader { geometry in
                Color.clear
                    .onAppear {
                        // This helps us get the frame of this session row
                    }
            }
        )
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .named("sidebarView"))
                .onChanged { value in
                    onDragChanged(value)
                }
                .onEnded { value in
                    onDragEnded(value)
                }
        )
    }
    
    private func startRenaming() {
        editedName = session.name
        isRenaming = true
        // Use a small delay to ensure the text field is rendered before focusing
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            isTextFieldFocused = true
        }
    }
    
    private func finishRenaming() {
        let trimmedName = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            onRename(trimmedName)
        }
        isRenaming = false
        isTextFieldFocused = false
    }
    
    private func cancelRenaming() {
        isRenaming = false
        isTextFieldFocused = false
        editedName = ""
    }
}

struct FavoriteTileView: View {
    let session: Session
    let isSelected: Bool
    let isDragged: Bool
    let onTap: () -> Void
    let onRemoveFromFavorites: () -> Void
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void
    let onArchive: () -> Void
    let onDragChanged: (DragGesture.Value) -> Void
    let onDragEnded: (DragGesture.Value) -> Void
    
    @State private var isHovered = false
    
    var body: some View {
        // Favicon only - centered in tile
        SessionFaviconView(session: session, size: 20)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.bar)
                            .shadow(color: Color.black.opacity(0.2), radius: 3, x: 0, y: 1)
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(0.1))
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(0.03))
                    }
                }
            )
            .overlay(
                // Audio indicator as overlay in bottom-right corner, overlapping favicon
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        SessionAudioIndicator(session: session)
                    }
                    .padding(.trailing, 10)
                    .padding(.bottom, 10)
                }
            )
            .opacity(isDragged ? 0.3 : 1.0)
            .animation(.easeOut(duration: 0.15), value: isDragged)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
            .onTapGesture {
                onTap()
            }
            .help(session.name) // Native tooltip for session name
        .contextMenu {
            Button(action: {
                onRemoveFromFavorites()
            }) {
                Label("Remove from Favorites", systemImage: "star.slash")
            }
            
            Divider()
            
            Button(action: {
                onMoveLeft()
            }) {
                Label("Move Left", systemImage: "arrow.left")
            }
            
            Button(action: {
                onMoveRight()
            }) {
                Label("Move Right", systemImage: "arrow.right")
            }
            
            Divider()
            
            Button(action: {
                onArchive()
            }) {
                Label("Archive Session", systemImage: "archivebox")
            }
        }
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .named("sidebarView"))
                .onChanged { value in
                    onDragChanged(value)
                }
                .onEnded { value in
                    onDragEnded(value)
                }
        )
    }
}
