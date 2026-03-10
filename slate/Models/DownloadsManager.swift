//
//  DownloadsManager.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import Foundation
import SwiftData
import AppKit

// Notification for download events
extension Notification.Name {
    static let downloadStarted = Notification.Name("downloadStarted")
}

@MainActor
class DownloadsManager: NSObject, ObservableObject {
    static let shared = DownloadsManager()
    
    @Published var activeDownloads: [UUID: URLSessionDownloadTask] = [:]
    @Published var overallProgress: Double = 0.0
    private var urlSession: URLSession?
    private var modelContext: ModelContext?
    
    // Computed property to check if there are active downloads
    var hasActiveDownloads: Bool {
        !activeDownloads.isEmpty
    }
    
    // Method to update overall download progress
    private func updateOverallProgress() {
        guard let modelContext = modelContext else { 
            overallProgress = 0.0
            return 
        }
        
        // Get all currently downloading items
        let activeDownloadIds = Set(activeDownloads.keys)
        
        // Find corresponding Download models
        let downloadingStatus = "downloading" // Use string literal instead of enum
        let fetchDescriptor = FetchDescriptor<Download>(
            predicate: #Predicate<Download> { download in
                activeDownloadIds.contains(download.id) && download.statusRawValue == downloadingStatus
            }
        )
        
        do {
            let activeDownloadModels = try modelContext.fetch(fetchDescriptor)
            
            if activeDownloadModels.isEmpty {
                overallProgress = 0.0
                return
            }
            
            // Calculate weighted average progress
            let totalBytes = activeDownloadModels.reduce(0) { $0 + $1.totalBytes }
            let downloadedBytes = activeDownloadModels.reduce(0) { $0 + $1.downloadedBytes }
            
            overallProgress = totalBytes > 0 ? Double(downloadedBytes) / Double(totalBytes) : 0.0
            
        } catch {
            print("Failed to fetch active downloads for progress: \(error)")
            overallProgress = 0.0
        }
    }
    
    // Downloads folder path
    private var downloadsDirectory: URL {
        // Try Downloads directory first
        let urls = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)
        if let downloadsURL = urls.first {
            // Test if we can access the Downloads directory
            do {
                let testFile = downloadsURL.appendingPathComponent(".slate_test")
                try "test".write(to: testFile, atomically: true, encoding: .utf8)
                try FileManager.default.removeItem(at: testFile)
                print("Using Downloads directory: \(downloadsURL.path)")
                return downloadsURL
            } catch {
                print("Cannot access Downloads directory: \(error). Using Documents instead.")
            }
        }
        
        // Fallback to Documents/Downloads
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fallbackURL = documentsURL.appendingPathComponent("Downloads")
        print("Using fallback downloads directory: \(fallbackURL.path)")
        return fallbackURL
    }
    
    override init() {
        super.init()
        setupURLSession()
    }
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }
    
    private func setupURLSession() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30.0
        configuration.timeoutIntervalForResource = 300.0
        urlSession = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    }
    
    // MARK: - Public Methods
    
    func startDownload(url: String, filename: String? = nil, session: Session? = nil) {
        guard let downloadURL = URL(string: url),
              let urlSession = urlSession,
              let modelContext = modelContext else {
            print("Failed to start download: Invalid URL or missing dependencies")
            return
        }
        
        // Generate filename if not provided
        let finalFilename = filename ?? generateFilename(from: downloadURL)
        
        // Create download model
        let download = Download(
            url: url,
            filename: finalFilename,
            originalFilename: filename,
            session: session
        )
        
        // Insert into SwiftData
        modelContext.insert(download)
        
        // Start download task
        let task = urlSession.downloadTask(with: downloadURL)
        activeDownloads[download.id] = task
        
        // Store download ID in task description for reference
        task.taskDescription = download.id.uuidString
        
        // Update status and start
        download.status = .downloading
        task.resume()
        
        // Update overall progress
        updateOverallProgress()
        
        // Save context
        do {
            try modelContext.save()
        } catch {
            print("Failed to save download: \(error)")
        }
        
        print("Started download: \(finalFilename) from \(url)")
        
        // Post notification that download started
        NotificationCenter.default.post(name: .downloadStarted, object: download)
    }
    
    func cancelDownload(_ download: Download) {
        guard let task = activeDownloads[download.id] else { return }
        
        task.cancel()
        activeDownloads.removeValue(forKey: download.id)
        download.cancel()
        
        // Save context
        do {
            try modelContext?.save()
        } catch {
            print("Failed to save download cancellation: \(error)")
        }
    }
    
    func pauseDownload(_ download: Download) {
        guard let task = activeDownloads[download.id] else { return }
        
        task.suspend()
        download.pause()
        
        // Save context
        do {
            try modelContext?.save()
        } catch {
            print("Failed to save download pause: \(error)")
        }
    }
    
    func resumeDownload(_ download: Download) {
        guard let task = activeDownloads[download.id] else {
            // If task doesn't exist, restart the download
            startDownload(url: download.url, filename: download.filename, session: download.session)
            return
        }
        
        task.resume()
        download.resume()
        
        // Save context
        do {
            try modelContext?.save()
        } catch {
            print("Failed to save download resume: \(error)")
        }
    }
    
    func openDownload(_ download: Download) {
        guard let localPath = download.localPath,
              FileManager.default.fileExists(atPath: localPath) else {
            print("Downloaded file not found at path: \(download.localPath ?? "nil")")
            return
        }
        
        let url = URL(fileURLWithPath: localPath)
        NSWorkspace.shared.open(url)
    }
    
    func showInFinder(_ download: Download) {
        guard let localPath = download.localPath,
              FileManager.default.fileExists(atPath: localPath) else {
            print("Downloaded file not found at path: \(download.localPath ?? "nil")")
            return
        }
        
        let url = URL(fileURLWithPath: localPath)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
    
    func deleteDownload(_ download: Download) {
        // Cancel active download if running
        if let task = activeDownloads[download.id] {
            task.cancel()
            activeDownloads.removeValue(forKey: download.id)
        }
        
        // Delete local file if exists
        if let localPath = download.localPath,
           FileManager.default.fileExists(atPath: localPath) {
            do {
                try FileManager.default.removeItem(atPath: localPath)
            } catch {
                print("Failed to delete downloaded file: \(error)")
            }
        }
        
        // Remove from SwiftData
        modelContext?.delete(download)
        
        // Save context
        do {
            try modelContext?.save()
        } catch {
            print("Failed to delete download from database: \(error)")
        }
    }
    
    // MARK: - Private Methods
    
    private func generateFilename(from url: URL) -> String {
        let pathExtension = url.pathExtension
        let lastPathComponent = url.lastPathComponent
        
        if !lastPathComponent.isEmpty && lastPathComponent != "/" {
            return lastPathComponent
        }
        
        // Fallback to timestamp-based filename
        let timestamp = DateFormatter.filename.string(from: Date())
        return pathExtension.isEmpty ? "download_\(timestamp)" : "download_\(timestamp).\(pathExtension)"
    }
    
    private func findDownload(by taskId: String) -> Download? {
        guard let downloadId = UUID(uuidString: taskId),
              let modelContext = modelContext else { return nil }
        
        let fetchDescriptor = FetchDescriptor<Download>(
            predicate: #Predicate<Download> { download in
                download.id == downloadId
            }
        )
        
        do {
            let downloads = try modelContext.fetch(fetchDescriptor)
            return downloads.first
        } catch {
            print("Failed to fetch download: \(error)")
            return nil
        }
    }
    
    private func generateUniqueFilePath(for filename: String) -> URL {
        let baseURL = downloadsDirectory.appendingPathComponent(filename)
        var finalURL = baseURL
        var counter = 1
        
        // Check if file already exists and generate unique name
        while FileManager.default.fileExists(atPath: finalURL.path) {
            let nameWithoutExtension = (filename as NSString).deletingPathExtension
            let pathExtension = (filename as NSString).pathExtension
            
            let newFilename = pathExtension.isEmpty 
                ? "\(nameWithoutExtension) (\(counter))"
                : "\(nameWithoutExtension) (\(counter)).\(pathExtension)"
            
            finalURL = downloadsDirectory.appendingPathComponent(newFilename)
            counter += 1
        }
        
        return finalURL
    }
}

// MARK: - URLSessionDownloadDelegate

extension DownloadsManager: @preconcurrency URLSessionDownloadDelegate {
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let taskId = downloadTask.taskDescription,
              let download = findDownload(by: taskId) else {
            print("Could not find download for completed task")
            return
        }
        
        print("Download finished, temporary file at: \(location.path)")
        
        // Ensure Downloads directory exists
        do {
            try FileManager.default.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true, attributes: nil)
        } catch {
            print("Failed to create downloads directory: \(error)")
        }
        
        // Generate unique file path
        let destinationURL = generateUniqueFilePath(for: download.filename)
        
        print("Moving file to: \(destinationURL.path)")
        
        do {
            // Ensure the temporary file exists before moving
            guard FileManager.default.fileExists(atPath: location.path) else {
                throw NSError(domain: "DownloadsManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Temporary download file not found at \(location.path)"])
            }
            
            print("Temporary file exists at: \(location.path)")
            
            // Check file size
            let attributes = try FileManager.default.attributesOfItem(atPath: location.path)
            let fileSize = attributes[.size] as? Int64 ?? 0
            print("Temporary file size: \(fileSize) bytes")
            
            // Remove destination file if it exists (shouldn't happen with unique names, but just in case)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                print("Removing existing file at destination: \(destinationURL.path)")
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            // Move downloaded file to final location
            try FileManager.default.moveItem(at: location, to: destinationURL)
            
            // Verify the file was moved successfully
            guard FileManager.default.fileExists(atPath: destinationURL.path) else {
                throw NSError(domain: "DownloadsManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "File was not found at destination after move"])
            }
            
            print("File moved successfully to: \(destinationURL.path)")
            
            // Update download model on main actor
            Task { @MainActor in
                download.markCompleted(localPath: destinationURL.path)
                
                // Remove from active downloads
                activeDownloads.removeValue(forKey: download.id)
                
                // Save context
                do {
                    try modelContext?.save()
                    print("Download completed and saved: \(download.filename)")
                } catch {
                    print("Failed to save completed download: \(error)")
                }
                
                // Post notification for UI updates
                NotificationCenter.default.post(name: .downloadCompleted, object: download)
            }
            
        } catch {
            print("Failed to move downloaded file from \(location.path) to \(destinationURL.path): \(error)")
            
            // Update download model on main actor
            Task { @MainActor in
                download.markFailed(error: "Failed to save file: \(error.localizedDescription)")
                
                // Remove from active downloads
                activeDownloads.removeValue(forKey: download.id)
                
                // Save context
                do {
                    try modelContext?.save()
                } catch {
                    print("Failed to save download error: \(error)")
                }
            }
        }
    }
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let taskId = downloadTask.taskDescription,
              let download = findDownload(by: taskId) else { return }
        
        // Update progress on main actor
        Task { @MainActor in
            download.updateProgress(
                downloadedBytes: totalBytesWritten,
                totalBytes: totalBytesExpectedToWrite
            )
            
            // Update overall progress for UI
            updateOverallProgress()
            
            // Save context periodically (every 1MB or 10% progress)
            if totalBytesWritten % (1024 * 1024) == 0 || 
               (totalBytesExpectedToWrite > 0 && Int(download.progress * 10) % 1 == 0) {
                do {
                    try modelContext?.save()
                } catch {
                    print("Failed to save download progress: \(error)")
                }
            }
        }
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let downloadTask = task as? URLSessionDownloadTask,
              let taskId = downloadTask.taskDescription,
              let download = findDownload(by: taskId) else { return }
        
        // Handle completion on main actor
        Task { @MainActor in
            // Remove from active downloads
            activeDownloads.removeValue(forKey: download.id)
            
            // Update overall progress
            updateOverallProgress()
            
            if let error = error {
                print("Download completed with error: \(error.localizedDescription)")
                
                // Check if it was cancelled by user
                if (error as NSError).code == NSURLErrorCancelled {
                    download.cancel()
                } else {
                    download.markFailed(error: error.localizedDescription)
                }
                
                // Save context
                do {
                    try modelContext?.save()
                } catch {
                    print("Failed to save download error: \(error)")
                }
            }
        }
    }
}

// MARK: - Extensions

extension DateFormatter {
    static let filename: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()
}

extension Notification.Name {
    static let downloadCompleted = Notification.Name("downloadCompleted")
}
