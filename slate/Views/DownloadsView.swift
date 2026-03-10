//
//  DownloadsView.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import SwiftUI
import SwiftData

struct DownloadsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Download.startedAt, order: .reverse) private var downloads: [Download]
    @StateObject private var downloadsManager = DownloadsManager.shared
    
    let onBack: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .foregroundColor(Color("Secondary"))
                        .font(.system(size: 16, weight: .medium))
                }
                .buttonStyle(.plain)
                .help("Back to sessions")
                
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(Color("Secondary"))
                    .font(.system(size: 10))
                Text("Downloads")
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
            
            // Downloads List
            VStack(spacing: 0) {
                if downloads.isEmpty {
                    // Empty state
                    emptyStateView
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(downloads) { download in
                                downloadRow(download: download)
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
            .background(Color.clear)
        }
        .onAppear {
            downloadsManager.setModelContext(modelContext)
        }
    }
    
    private var emptyStateView: some View {
        HStack(spacing: 12) {
            // Icon with subtle gradient background
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color.blue.opacity(0.1),
                                Color.green.opacity(0.05)
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 32, height: 32)
                
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(Color("Secondary"))
                    .font(.system(size: 14, weight: .medium))
            }
            
            VStack(spacing: 4) {
                Text("No downloads yet")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(Color("Secondary"))
                    .kerning(0.1)
                    .lineSpacing(1)
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
    
    private func downloadRow(download: Download) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top row: filename and actions
            HStack {
                // File icon based on extension
                Image(systemName: fileIcon(for: download.filename))
                    .foregroundColor(fileIconColor(for: download.filename))
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 16)
                
                VStack(alignment: .leading, spacing: 2) {
                    // Filename (show actual filename for completed downloads, original for others)
                    Text(download.isCompleted ? download.actualFilename : download.filename)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(download.isCompleted && !download.fileExistsOnDisk ? Color.secondary : Color.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .strikethrough(download.isCompleted && !download.fileExistsOnDisk, color: Color.secondary)
                    
                    // Status and size info
                    HStack(spacing: 4) {
                        statusIndicator(for: download)
                        
                        if download.totalBytes > 0 {
                            Text("•")
                                .font(.system(size: 8))
                                .foregroundColor(Color("Secondary"))
                            
                            if download.isActive {
                                Text("\(download.downloadedSize) / \(download.fileSize)")
                                    .font(.system(size: 9, weight: .regular, design: .rounded))
                                    .foregroundColor(Color("Secondary"))
                            } else {
                                Text(download.fileSize)
                                    .font(.system(size: 9, weight: .regular, design: .rounded))
                                    .foregroundColor(Color("Secondary"))
                            }
                        }
                        
                        Spacer()
                        
                        // Action buttons
                        HStack(spacing: 4) {
                            actionButtons(for: download)
                        }
                    }
                }
            }
            
            // Progress bar for active downloads
            if download.isActive && download.progress > 0 {
                ProgressView(value: download.progress)
                    .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                    .frame(height: 2)
                    .padding(.leading, 20) // Align with filename
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.clear)
        )
        .contentShape(Rectangle())
        .contextMenu {
            contextMenu(for: download)
        }
        .onTapGesture {
            if download.isCompleted && download.fileExistsOnDisk {
                downloadsManager.openDownload(download)
            }
        }
    }
    
    private func statusIndicator(for download: Download) -> some View {
        Group {
            switch download.status {
            case .pending:
                HStack(spacing: 2) {
                    Image(systemName: "clock")
                        .font(.system(size: 8))
                    Text("Pending")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                }
                .foregroundColor(.orange)
                
            case .downloading:
                HStack(spacing: 2) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 8))
                    Text("\(Int(download.progress * 100))%")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                }
                .foregroundColor(.blue)
                
            case .completed:
                HStack(spacing: 2) {
                    Image(systemName: download.fileExistsOnDisk ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 8))
                    Text(download.fileExistsOnDisk ? "Completed" : "File Deleted")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                }
                .foregroundColor(download.fileExistsOnDisk ? Color("Secondary") : .orange)
                
            case .failed:
                HStack(spacing: 2) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 8))
                    Text("Failed")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                }
                .foregroundColor(.red)
                
            case .cancelled:
                HStack(spacing: 2) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 8))
                    Text("Cancelled")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                }
                .foregroundColor(.gray)
                
            case .paused:
                HStack(spacing: 2) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 8))
                    Text("Paused")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                }
                .foregroundColor(.orange)
            }
        }
    }
    
    @ViewBuilder
    private func actionButtons(for download: Download) -> some View {
        switch download.status {
        case .downloading:
            Button(action: { downloadsManager.pauseDownload(download) }) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.blue)
            }
            .buttonStyle(.plain)
            .help("Pause download")
            
            Button(action: { downloadsManager.cancelDownload(download) }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
            .help("Cancel download")
            
        case .paused:
            Button(action: { downloadsManager.resumeDownload(download) }) {
                Image(systemName: "play.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.green)
            }
            .buttonStyle(.plain)
            .help("Resume download")
            
            Button(action: { downloadsManager.cancelDownload(download) }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
            .help("Cancel download")
            
        case .completed:
            if download.fileExistsOnDisk {
                Button(action: { downloadsManager.showInFinder(download) }) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.blue)
                }
                .buttonStyle(.plain)
                .help("Show in Finder")
            } else {
                // File was deleted, offer to re-download
                Button(action: { 
                    downloadsManager.startDownload(
                        url: download.url, 
                        filename: download.filename,
                        session: download.session
                    )
                }) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.blue)
                }
                .buttonStyle(.plain)
                .help("Re-download file")
            }
            
        case .failed, .cancelled:
            Button(action: { 
                downloadsManager.startDownload(
                    url: download.url, 
                    filename: download.filename,
                    session: download.session
                )
            }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10))
                    .foregroundColor(.blue)
            }
            .buttonStyle(.plain)
            .help("Retry download")
            
        default:
            EmptyView()
        }
        
        // Delete button (always available)
        Button(action: { downloadsManager.deleteDownload(download) }) {
            Image(systemName: "trash.fill")
                .font(.system(size: 10))
                .foregroundColor(.red)
        }
        .buttonStyle(.plain)
        .help("Delete download")
    }
    
    @ViewBuilder
    private func contextMenu(for download: Download) -> some View {
        if download.isCompleted {
            if download.fileExistsOnDisk {
                Button("Open") {
                    downloadsManager.openDownload(download)
                }
                
                Button("Show in Finder") {
                    downloadsManager.showInFinder(download)
                }
            } else {
                Button("Re-download") {
                    downloadsManager.startDownload(
                        url: download.url,
                        filename: download.filename,
                        session: download.session
                    )
                }
            }
            
            Divider()
        }
        
        if download.status == .downloading {
            Button("Pause") {
                downloadsManager.pauseDownload(download)
            }
        } else if download.status == .paused {
            Button("Resume") {
                downloadsManager.resumeDownload(download)
            }
        } else if download.status == .failed || download.status == .cancelled {
            Button("Retry") {
                downloadsManager.startDownload(
                    url: download.url,
                    filename: download.filename,
                    session: download.session
                )
            }
        }
        
        if download.isActive {
            Button("Cancel") {
                downloadsManager.cancelDownload(download)
            }
        }
        
        Divider()
        
        Button("Delete", role: .destructive) {
            downloadsManager.deleteDownload(download)
        }
    }
    
    private func fileIcon(for filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        
        switch ext {
        case "pdf":
            return "doc.richtext.fill"
        case "zip", "rar", "7z", "tar", "gz":
            return "archivebox.fill"
        case "jpg", "jpeg", "png", "gif", "bmp", "tiff", "webp":
            return "photo.fill"
        case "mp4", "mov", "avi", "mkv", "flv", "wmv":
            return "video.fill"
        case "mp3", "wav", "aac", "flac", "ogg":
            return "music.note"
        case "doc", "docx":
            return "doc.text.fill"
        case "xls", "xlsx":
            return "tablecells.fill"
        case "ppt", "pptx":
            return "rectangle.stack.fill"
        case "txt", "rtf":
            return "doc.plaintext.fill"
        case "dmg", "pkg", "exe", "msi":
            return "shippingbox.fill"
        case "iso", "img":
            return "opticaldiscdrive.fill"
        default:
            return "doc.fill"
        }
    }
    
    private func fileIconColor(for filename: String) -> Color {
        let ext = (filename as NSString).pathExtension.lowercased()
        
        switch ext {
        case "pdf":
            return .red
        case "zip", "rar", "7z", "tar", "gz":
            return .orange
        case "jpg", "jpeg", "png", "gif", "bmp", "tiff", "webp":
            return .green
        case "mp4", "mov", "avi", "mkv", "flv", "wmv":
            return .purple
        case "mp3", "wav", "aac", "flac", "ogg":
            return .pink
        case "doc", "docx", "xls", "xlsx", "ppt", "pptx":
            return .blue
        case "txt", "rtf":
            return .gray
        case "dmg", "pkg", "exe", "msi":
            return .brown
        case "iso", "img":
            return .cyan
        default:
            return .secondary
        }
    }
}

#Preview {
    DownloadsView(onBack: {})
        .modelContainer(for: [Download.self, Session.self], inMemory: true)
        .frame(width: 280)
}
