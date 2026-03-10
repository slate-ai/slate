//
//  ArchivedSessionsView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/9/25.
//

import SwiftUI
import SwiftData

struct ArchivedSessionsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Session> { session in
        session.isArchived == true
    }, sort: \Session.archivedAt, order: .reverse) private var archivedSessions: [Session]
    
    @State private var searchText: String = ""
    
    let onRestore: (Session) -> Void
    let onBack: () -> Void
    
    // Computed property to filter sessions based on search text
    private var filteredSessions: [Session] {
        if searchText.isEmpty {
            return archivedSessions
        } else {
            return archivedSessions.filter { session in
                // Search in session name
                session.name.localizedCaseInsensitiveContains(searchText) ||
                // Search in tab titles
                session.tabs.contains { tab in
                    tab.title.localizedCaseInsensitiveContains(searchText)
                }
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .foregroundColor(Color("Secondary"))
                        .font(.system(size: 16, weight: .medium))
                }
                .buttonStyle(.plain)
                .help("Back to sessions")
                
                Text("Archived Sessions")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color("Secondary"))
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(Color("Secondary").opacity(0.3))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            
            // Search box
            HStack {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Color("Secondary"))
                
                TextField("Search archived sessions...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundColor(Color("Foreground"))
                
                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color("Secondary"))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(.ultraThinMaterial)
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            
            // Archived sessions list
            VStack(spacing: 0) {
                if archivedSessions.isEmpty {
                    emptyStateView
                } else if filteredSessions.isEmpty && !searchText.isEmpty {
                    // No search results
                    VStack(spacing: 16) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 32))
                            .foregroundColor(Color("Secondary").opacity(0.6))
                        
                        Text("No Results Found")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color("Secondary"))
                        
                        Text("Try searching with different keywords")
                            .font(.system(size: 12))
                            .foregroundColor(Color("Secondary").opacity(0.8))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 40)
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(filteredSessions, id: \.id) { session in
                                archivedSessionRow(session: session)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.thinMaterial)
            )
            .padding(.horizontal, 8)
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "archivebox")
                .font(.system(size: 32))
                .foregroundColor(Color("Secondary").opacity(0.6))
            
            Text("No Archived Sessions")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color("Secondary"))
            
            Text("Deleted sessions will appear here")
                .font(.system(size: 12))
                .foregroundColor(Color("Secondary").opacity(0.8))
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
    
    private func archivedSessionRow(session: Session) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SessionFaviconView(session: session, size: 16)
                    .padding(.leading, 6)
                
                VStack(alignment: .leading, spacing: 2) {
                    SessionTitleView(session: session, fontSize: 13, fontWeight: .medium)
                    
                    if !session.tabs.isEmpty {
                        Text("\(session.tabs.count) tab\(session.tabs.count == 1 ? "" : "s")")
                            .font(.system(size: 10))
                            .foregroundColor(Color("Secondary"))
                    }
                }
                
                Spacer()
                
                // Action buttons
                HStack(spacing: 8) {
                    // Restore button
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            onRestore(session)
                        }
                    }) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12))
                            .foregroundColor(.blue)
                    }
                    .buttonStyle(.plain)
                    .help("Restore session")
                    
                    // Permanent delete button
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            permanentlyDeleteSession(session)
                        }
                    }) {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                    .help("Delete permanently")
                }
                .padding(.trailing, 4)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)
        )
        .contentShape(Rectangle())
    }
    
    private func formatRelativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    // MARK: - Session Management Functions
    
    private func permanentlyDeleteSession(_ session: Session) {
        withAnimation {
            modelContext.delete(session)
            
            // Save context
            try? modelContext.save()
        }
    }
}

#Preview {
    ArchivedSessionsView(
        onRestore: { _ in },
        onBack: {}
    )
    .modelContainer(for: Session.self, inMemory: true)
}
