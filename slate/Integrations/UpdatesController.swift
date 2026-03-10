//
//  UpdatesController.swift
//  slate
//
//  Created by Assistant on 9/10/25.
//

import Foundation
import AppKit
import UniformTypeIdentifiers
import SwiftUI

final class UpdatesController: NSObject, ObservableObject {
    
    static let shared = UpdatesController()

    private let config = AppConfig.shared
    
    // Download management
    private var currentDownloadTask: URLSessionDownloadTask?
    private var downloadProgressWindow: NSWindow?
    
    // Auto-update settings
    @Published var isAutoUpdateEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAutoUpdateEnabled, forKey: "AutoUpdateEnabled")
            print("[UpdatesController] Auto-update setting changed to: \(isAutoUpdateEnabled)")
        }
    }
    
    private override init() {
        // Initialize the auto-update setting from UserDefaults
        self.isAutoUpdateEnabled = UserDefaults.standard.object(forKey: "AutoUpdateEnabled") as? Bool ?? true
        
        super.init()
        print("[UpdatesController] Initializing custom update controller")
        print("[UpdatesController] Auto-update enabled: \(isAutoUpdateEnabled)")
    }

    func checkForUpdates() {
        print("[UpdatesController] Manual update check requested")
        checkForUpdatesFromServer(isManualCheck: true)
    }
    
    func checkForUpdatesInBackground() {
        print("[UpdatesController] Background update check requested")
        
        // Check if auto-updates are enabled
        if !isAutoUpdateEnabled {
            print("[UpdatesController] Auto-updates disabled by user, skipping background check")
            return
        }
        
        print("[UpdatesController] Auto-updates enabled, proceeding with check")
        print("[UpdatesController] App environment: \(AppEnvironment.current)")
        print("[UpdatesController] Update check URL: \(config.updateCheckURL)")
        checkForUpdatesFromServer(isManualCheck: false)
    }
    
    // MARK: - Update Check Implementation
    
    private func checkForUpdatesFromServer(isManualCheck: Bool) {
        print("[UpdatesController] Checking for updates from server... (manual: \(isManualCheck))")
        
        guard let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else {
            showErrorAlert("Unable to determine current app version")
            return
        }
        
        guard let currentBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String else {
            showErrorAlert("Unable to determine current app build")
            return
        }
        
        print("[UpdatesController] Current version: \(currentVersion) (\(currentBuild))")
        
        // GitHub API doesn't need query parameters - use direct URL
        guard let url = URL(string: config.updateCheckURL) else {
            showErrorAlert("Invalid GitHub API URL")
            return
        }
        
        print("[UpdatesController] Request URL: \(url.absoluteString)")
        
        // Create GET request
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                // Log response details
                if let httpResponse = response as? HTTPURLResponse {
                    print("[UpdatesController] Update check response status: \(httpResponse.statusCode)")
                    if httpResponse.statusCode != 200 {
                        print("[UpdatesController] Non-200 response: \(httpResponse)")
                    }
                }
                
                if let error = error {
                    print("[UpdatesController] Update check failed: \(error.localizedDescription)")
                    print("[UpdatesController] Error details: \(error)")
                    self?.showErrorAlert("Failed to check for updates: \(error.localizedDescription)")
                    return
                }
                
                guard let data = data else {
                    print("[UpdatesController] ERROR: No data received from update server")
                    self?.showErrorAlert("No data received from update server")
                    return
                }
                
                print("[UpdatesController] Received \(data.count) bytes of response data")
                if let responseString = String(data: data, encoding: .utf8) {
                    print("[UpdatesController] Response data: \(responseString)")
                }
                
                self?.parseUpdateResponse(data: data, currentVersion: currentVersion, isManualCheck: isManualCheck)
            }
        }
        
        task.resume()
    }
    
    private func parseUpdateResponse(data: Data, currentVersion: String, isManualCheck: Bool) {
        print("[UpdatesController] parseUpdateResponse called with currentVersion: \(currentVersion), manual: \(isManualCheck)")

        do {
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                print("[UpdatesController] Failed to parse JSON or JSON is not a dictionary")
                if isManualCheck {
                    showNoUpdatesAlert()
                }
                return
            }

            print("[UpdatesController] Successfully parsed GitHub JSON: \(json)")

            // Parse GitHub API response format
            let transformedResponse = transformGitHubResponse(json)

            let latestVersion = transformedResponse["latest_version"] as? String ?? "Unknown"
            let downloadURL = transformedResponse["download_url"] as? String
            let manualUpdateURL = transformedResponse["manual_update_url"] as? String
            let releaseNotes = transformedResponse["release_notes"] as? String
            let minimumSystemVersion = transformedResponse["minimum_system_version"] as? String
            
            print("[UpdatesController] Parsed values:")
            print("[UpdatesController]   - Latest version: \(latestVersion)")
            print("[UpdatesController]   - Download URL: \(downloadURL ?? "nil")")
            print("[UpdatesController]   - Manual Update URL: \(manualUpdateURL ?? "nil")")
            print("[UpdatesController]   - Release notes: \(releaseNotes ?? "nil")")
            print("[UpdatesController]   - Min system version: \(minimumSystemVersion ?? "nil")")
            
            print("[UpdatesController] Current version: \(currentVersion), Latest version: \(latestVersion)")
            
            // Check if update is needed based on version comparison
            let hasNewerVersion = isNewerVersion(latest: latestVersion, current: currentVersion)
            print("[UpdatesController] Update needed: \(hasNewerVersion)")
            
            if hasNewerVersion {
                print("[UpdatesController] Update is available, checking system requirements...")
                
                // Check system requirements if specified
                if let minSystemVersion = minimumSystemVersion {
                    let currentSystemVersion = ProcessInfo.processInfo.operatingSystemVersionString
                    let systemMeetsRequirements = checkSystemRequirements(minimum: minSystemVersion)
                    
                    print("[UpdatesController] Minimum system version: \(minSystemVersion)")
                    print("[UpdatesController] Current system: \(currentSystemVersion)")
                    print("[UpdatesController] System meets requirements: \(systemMeetsRequirements)")
                    
                    // if !systemMeetsRequirements {
                    //     showSystemRequirementAlert(latestVersion: latestVersion, minimumSystem: minSystemVersion)
                    //     return
                    // }
                }
                
                print("[UpdatesController] Showing update available alert...")
                showUpdateAvailableAlert(
                    latestVersion: latestVersion,
                    downloadURL: downloadURL,
                    manualUpdateURL: manualUpdateURL,
                    releaseNotes: releaseNotes
                )
            } else {
                print("[UpdatesController] No update needed, showing no updates alert for manual check: \(isManualCheck)")
                if isManualCheck {
                    showNoUpdatesAlert()
                }
            }
            
        } catch {
            print("[UpdatesController] Failed to parse update response: \(error)")
            print("[UpdatesController] Error details: \(error.localizedDescription)")
            showErrorAlert("Failed to parse GitHub response")
        }
    }

    /// Transforms GitHub Releases API response to the expected format
    private func transformGitHubResponse(_ githubJson: [String: Any]) -> [String: Any] {
        // Extract version from tag_name (remove 'v' prefix if present)
        let tagName = githubJson["tag_name"] as? String ?? ""
        let version = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName

        // Extract release notes from body
        let releaseNotes = githubJson["body"] as? String ?? ""

        // Extract assets for download URLs
        let assets = githubJson["assets"] as? [[String: Any]] ?? []

        // Find .zip file (for automatic updates) and .dmg file (for manual downloads)
        var downloadURL: String?
        var manualUpdateURL: String?

        for asset in assets {
            guard let name = asset["name"] as? String,
                  let browserDownloadURL = asset["browser_download_url"] as? String else {
                continue
            }

            if name.hasSuffix(".zip") && downloadURL == nil {
                downloadURL = browserDownloadURL
            } else if name.hasSuffix(".dmg") && manualUpdateURL == nil {
                manualUpdateURL = browserDownloadURL
            }
        }

        // Extract publish date
        let publishedAt = githubJson["published_at"] as? String ?? ""

        // Parse minimum system version from release notes or use default
        let minimumSystemVersion = extractMinimumSystemVersion(from: releaseNotes) ?? "15.0"

        let transformed: [String: Any] = [
            "latest_version": version,
            "download_url": downloadURL ?? "",
            "manual_update_url": manualUpdateURL ?? downloadURL ?? "",
            "release_notes": releaseNotes,
            "pub_date": publishedAt,
            "minimum_system_version": minimumSystemVersion
        ]

        print("[UpdatesController] Transformed response: \(transformed)")
        return transformed
    }

    /// Extracts minimum system version from release notes or returns nil
    private func extractMinimumSystemVersion(from releaseNotes: String) -> String? {
        // Look for patterns like "Requires macOS 15.0+" or "minimum macOS: 14.0"
        let patterns = [
            #"[Rr]equires macOS ([\d\.]+)"#,
            #"[Mm]inimum macOS:?\s*([\d\.]+)"#,
            #"macOS ([\d\.]+)\+"#
        ]

        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: releaseNotes, range: NSRange(releaseNotes.startIndex..., in: releaseNotes)),
               let versionRange = Range(match.range(at: 1), in: releaseNotes) {
                return String(releaseNotes[versionRange])
            }
        }

        return nil
    }
    
    // MARK: - UI Alerts
    
    private func showUpdateAvailableAlert(latestVersion: String, downloadURL: String?, manualUpdateURL: String?, releaseNotes: String?) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Update Available"
            
            var informativeText = "A new version (\(latestVersion)) is available."
            if let releaseNotes = releaseNotes, !releaseNotes.isEmpty {
                informativeText += "\n\nWhat's new:\n\(releaseNotes)"
            }
            informativeText += "\n\nThe update will be downloaded and installed automatically. The app will restart when complete."
            alert.informativeText = informativeText
            
            if let unwrappedDownloadURL = downloadURL {
                //alert.addButton(withTitle: "Install Update")
                alert.addButton(withTitle: "Download Manually")
                alert.addButton(withTitle: "Later")
                
                let response = alert.runModal()
                switch response {
                // case .alertFirstButtonReturn:
                //     // Install automatically
                //     self.downloadAndInstallUpdate(from: unwrappedDownloadURL, version: latestVersion)
                case .alertFirstButtonReturn:
                    // Open manual download URL
                    if let manualURL = manualUpdateURL, !manualURL.isEmpty {
                        if let url = URL(string: manualURL) {
                            NSWorkspace.shared.open(url)
                        }
                    } else if !unwrappedDownloadURL.isEmpty {
                        if let url = URL(string: unwrappedDownloadURL) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                default:
                    // Later - do nothing
                    break
                }
            } else {
                alert.addButton(withTitle: "OK")
                alert.runModal()
            }
        }
    }
    
    private func showNoUpdatesAlert() {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "You are up to date!"
            alert.informativeText = "You are running the latest version of the app."
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }
    
    private func showErrorAlert(_ message: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Update Check Failed"
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }
    
    private func showSystemRequirementAlert(latestVersion: String, minimumSystem: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "System Requirements Not Met"
            alert.informativeText = "A new version (\(latestVersion)) is available, but it requires macOS \(minimumSystem) or later. Please update your system to install this version."
            alert.alertStyle = .informational
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }
    
    // MARK: - Version Comparison
    
    private func isNewerVersion(latest: String, current: String) -> Bool {
        // Clean version strings (remove 'v' prefix if present)
        let cleanLatest = latest.replacingOccurrences(of: "v", with: "")
        let cleanCurrent = current.replacingOccurrences(of: "v", with: "")
        
        // Split into components and convert to integers
        let latestComponents = cleanLatest.split(separator: ".").compactMap { Int($0) }
        let currentComponents = cleanCurrent.split(separator: ".").compactMap { Int($0) }
        
        // Compare each component
        let maxComponents = max(latestComponents.count, currentComponents.count)
        
        for i in 0..<maxComponents {
            let latestPart = i < latestComponents.count ? latestComponents[i] : 0
            let currentPart = i < currentComponents.count ? currentComponents[i] : 0
            
            if latestPart > currentPart {
                return true // Latest is newer
            } else if latestPart < currentPart {
                return false // Current is newer
            }
            // If equal, continue to next component
        }
        
        return false // Versions are equal
    }
    
    private func checkSystemRequirements(minimum: String) -> Bool {
        let currentVersion = ProcessInfo.processInfo.operatingSystemVersion
        
        // Parse minimum version string (e.g., "11.0", "12.0", "13.0")
        let minComponents = minimum.split(separator: ".").compactMap { Int($0) }
        guard !minComponents.isEmpty else { return true } // If can't parse, assume compatible
        
        let minMajor = minComponents[0]
        let minMinor = minComponents.count > 1 ? minComponents[1] : 0
        let minPatch = minComponents.count > 2 ? minComponents[2] : 0
        
        // Compare with current system version
        if currentVersion.majorVersion > minMajor {
            return true
        } else if currentVersion.majorVersion == minMajor {
            if currentVersion.minorVersion > minMinor {
                return true
            } else if currentVersion.minorVersion == minMinor {
                return currentVersion.patchVersion >= minPatch
            }
        }
        
        return false
    }
    
    // MARK: - Automatic Update Installation
    
    private func downloadAndInstallUpdate(from urlString: String, version: String) {
        guard let url = URL(string: urlString) else {
            print("[UpdatesController] ERROR: Invalid download URL: \(urlString)")
            showErrorAlert("Invalid download URL")
            return
        }
        
        print("[UpdatesController] Starting download of update \(version) from \(urlString)")
        
        // Show progress window
        showDownloadProgress(for: version)
        
        // Create download task with more detailed logging
        currentDownloadTask = URLSession.shared.downloadTask(with: url) { [weak self] tempURL, response, error in
            DispatchQueue.main.async {
                self?.hideDownloadProgress()
                
                // Log response details
                if let httpResponse = response as? HTTPURLResponse {
                    print("[UpdatesController] Download response status: \(httpResponse.statusCode)")
                    print("[UpdatesController] Response headers: \(httpResponse.allHeaderFields)")
                }
                
                if let error = error {
                    print("[UpdatesController] Download failed: \(error.localizedDescription)")
                    print("[UpdatesController] Error details: \(error)")
                    self?.showErrorAlert("Download failed: \(error.localizedDescription)")
                    return
                }
                
                guard let tempURL = tempURL else {
                    print("[UpdatesController] ERROR: Download failed - No file received")
                    self?.showErrorAlert("Download failed: No file received")
                    return
                }
                
                // Check if the downloaded file exists and get its size
                do {
                    let attributes = try FileManager.default.attributesOfItem(atPath: tempURL.path)
                    let fileSize = attributes[.size] as? Int64 ?? 0
                    print("[UpdatesController] Download completed successfully")
                    print("[UpdatesController] Downloaded file: \(tempURL.path)")
                    print("[UpdatesController] File size: \(fileSize) bytes")
                } catch {
                    print("[UpdatesController] Warning: Could not get file attributes: \(error)")
                }
                
                print("[UpdatesController] Proceeding to install update...")
                self?.installUpdate(from: tempURL, version: version)
            }
        }
        
        print("[UpdatesController] Download task created, starting download...")
        currentDownloadTask?.resume()
        print("[UpdatesController] Download task resumed")
    }
    
    private func installUpdate(from tempURL: URL, version: String) {
        do {
            // Get the current app bundle path
            let currentAppPath = Bundle.main.bundlePath
            
            // Create temporary directory for extraction
            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("slate-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            
            print("[UpdatesController] Extracting update to: \(tempDir.path)")
            
            // Extract the ZIP file
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            process.arguments = ["-q", tempURL.path, "-d", tempDir.path]
            
            try process.run()
            process.waitUntilExit()
            
            if process.terminationStatus != 0 {
                showErrorAlert("Failed to extract update archive")
                return
            }
            
            // Find the .app bundle in the extracted files
            let contents = try FileManager.default.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
            guard let newAppURL = contents.first(where: { $0.pathExtension == "app" }) else {
                showErrorAlert("Could not find app bundle in update archive")
                return
            }
            
            print("[UpdatesController] Found new app at: \(newAppURL.path)")
            
            // Prepare the installation
            self.performAppReplacement(currentAppPath: currentAppPath, newAppURL: newAppURL, version: version)
            
        } catch {
            print("[UpdatesController] Installation error: \(error)")
            showErrorAlert("Installation failed: \(error.localizedDescription)")
        }
    }
    
    private func performAppReplacement(currentAppPath: String, newAppURL: URL, version: String) {
        print("[UpdatesController] performAppReplacement called")
        print("[UpdatesController] currentAppPath: \(currentAppPath)")
        print("[UpdatesController] newAppURL: \(newAppURL)")
        print("[UpdatesController] version: \(version)")
        
        let alert = NSAlert()
        alert.messageText = "Ready to Install Update"
        alert.informativeText = "The update is ready to install. The app will quit and restart automatically with version \(version)."
        alert.addButton(withTitle: "Install Now")
        alert.addButton(withTitle: "Cancel")
        
        let response = alert.runModal()
        print("[UpdatesController] Alert response: \(response.rawValue)")
        
        if response == .alertFirstButtonReturn {
            print("[UpdatesController] User chose to install update")
            
            // Verify the new app exists before proceeding
            guard FileManager.default.fileExists(atPath: newAppURL.path) else {
                print("[UpdatesController] ERROR: New app not found at \(newAppURL.path)")
                showErrorAlert("Update file not found. Please try downloading again.")
                return
            }
            print("[UpdatesController] Verified new app exists at: \(newAppURL.path)")
            
            // Get current process ID for the script to kill the right process
            let currentPID = ProcessInfo.processInfo.processIdentifier
            print("[UpdatesController] Current process PID: \(currentPID)")
            
            // Create installation script
            let scriptContent = createInstallationScript(
                currentAppPath: currentAppPath, 
                newAppPath: newAppURL.path, 
                currentPID: currentPID
            )
            
            // Write script to temporary location with a unique name
            let timestamp = Int(Date().timeIntervalSince1970)
            let scriptURL = FileManager.default.temporaryDirectory.appendingPathComponent("slate-install-\(timestamp).sh")
            
            do {
                print("[UpdatesController] Writing script to: \(scriptURL.path)")
                try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
                print("[UpdatesController] Script written successfully")
                
                // Make script executable
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
                print("[UpdatesController] Made script executable")
                
                // Verify script was created
                let scriptExists = FileManager.default.fileExists(atPath: scriptURL.path)
                print("[UpdatesController] Script exists check: \(scriptExists)")
                
                guard scriptExists else {
                    print("[UpdatesController] ERROR: Script was not created successfully")
                    showErrorAlert("Failed to create installation script")
                    return
                }
                
                // Get script file size for verification
                do {
                    let attributes = try FileManager.default.attributesOfItem(atPath: scriptURL.path)
                    let fileSize = attributes[.size] as? Int ?? 0
                    print("[UpdatesController] Script file size: \(fileSize) bytes")
                } catch {
                    print("[UpdatesController] Could not get script file attributes: \(error)")
                }
                
                print("[UpdatesController] Created installation script at: \(scriptURL.path)")
                
                // Launch script using Process with proper detachment
                print("[UpdatesController] Launching script with Process...")
                
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/bash")
                process.arguments = [scriptURL.path]
                
                // Don't capture output to avoid blocking
                process.standardOutput = nil
                process.standardError = nil
                process.standardInput = nil
                
                print("[UpdatesController] Starting process...")
                try process.run()
                
                // Don't wait for the process - let it run independently
                print("[UpdatesController] Process started successfully, PID: \(process.processIdentifier)")
                
                // Give the script a moment to start, then quit
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    print("[UpdatesController] Quitting app for update installation...")
                    NSApplication.shared.terminate(nil)
                }
                
            } catch {
                print("[UpdatesController] ERROR: Failed to create or execute installation script: \(error)")
                print("[UpdatesController] Error details: \(error.localizedDescription)")
                if let nsError = error as NSError? {
                    print("[UpdatesController] Error domain: \(nsError.domain), code: \(nsError.code)")
                    print("[UpdatesController] Error userInfo: \(nsError.userInfo)")
                }
                showErrorAlert("Failed to create installation script: \(error.localizedDescription)")
            }
        } else {
            print("[UpdatesController] User cancelled installation")
        }
    }
    
    private func createInstallationScript(currentAppPath: String, newAppPath: String, currentPID: Int32) -> String {
        // Always install to /Applications/Slate.app for consistency
        let installationPath = "/Applications/Slate.app"
        
        return """
        #!/bin/bash
        
        # Log to a file for debugging (with timestamp)
        LOG_FILE="/tmp/slate-update-$(date +%Y%m%d-%H%M%S).log"
        exec > "$LOG_FILE" 2>&1
        echo "Logging to: $LOG_FILE"
        
        echo "=== Slate Update Installation Script ==="
        echo "Started at: $(date)"
        echo "Current app (development): \(currentAppPath)"
        echo "New app: \(newAppPath)"
        echo "Installation target: \(installationPath)"
        echo "Current app PID: \(currentPID)"
        
        # Wait for the app to quit gracefully
        echo "Waiting for app to quit gracefully..."
        sleep 3
        
        # Check if the specific PID is still running
        if kill -0 \(currentPID) 2>/dev/null; then
            echo "App process \(currentPID) still running, waiting longer..."
            sleep 5
            
            # If still running, force kill it
            if kill -0 \(currentPID) 2>/dev/null; then
                echo "Force killing app process \(currentPID)..."
                kill -9 \(currentPID) 2>/dev/null || echo "Could not kill process \(currentPID)"
                sleep 2
            fi
        else
            echo "App process \(currentPID) has quit successfully"
        fi
        
        # Double-check for any remaining Slate processes
        echo "Checking for any remaining Slate processes..."
        REMAINING_PIDS=$(pgrep -f "Slate" | grep -v $$ | tr '\n' ' ')
        if [ -n "$REMAINING_PIDS" ]; then
            echo "Found remaining Slate processes: $REMAINING_PIDS"
            echo "Killing remaining processes..."
            pkill -f "Slate" || echo "No additional processes to kill"
            sleep 2
        else
            echo "No remaining Slate processes found"
        fi
        
        # Verify the new app exists
        if [ ! -d "\(newAppPath)" ]; then
            echo "ERROR: New app not found at \(newAppPath)"
            exit 1
        fi
        echo "Verified new app exists at: \(newAppPath)"
        
        # Get version info from new app
        NEW_VERSION=$(plutil -p "\(newAppPath)/Contents/Info.plist" | grep CFBundleShortVersionString | cut -d'"' -f4 2>/dev/null || echo "unknown")
        echo "New app version: $NEW_VERSION"
        
        # Create backup of the installed app (if it exists)
        BACKUP_PATH=""
        if [ -d "\(installationPath)" ]; then
            BACKUP_PATH="\(installationPath).backup-$(date +%s)"
            echo "Creating backup at: $BACKUP_PATH"
            
            # Get current version for logging
            CURRENT_VERSION=$(plutil -p "\(installationPath)/Contents/Info.plist" | grep CFBundleShortVersionString | cut -d'"' -f4 2>/dev/null || echo "unknown")
            echo "Current app version: $CURRENT_VERSION"
            
            # Move to backup (don't use cp to avoid permission issues)
            if mv "\(installationPath)" "$BACKUP_PATH"; then
                echo "Backup created successfully"
            else
                echo "ERROR: Failed to create backup"
                exit 1
            fi
        else
            echo "No existing app to backup"
        fi
        
        # Install new app to /Applications
        echo "Installing new version to /Applications..."
        
        # Use cp -pR to preserve all attributes including code signature
        if cp -pR "\(newAppPath)" "\(installationPath)"; then
            echo "App copied successfully"
        else
            echo "ERROR: Failed to copy new app"
            # Restore backup if it exists
            if [ -n "$BACKUP_PATH" ] && [ -d "$BACKUP_PATH" ]; then
                echo "Restoring backup..."
                mv "$BACKUP_PATH" "\(installationPath)"
            fi
            exit 1
        fi
        
        # Verify installation by checking the app bundle and version
        if [ -d "\(installationPath)" ] && [ -f "\(installationPath)/Contents/Info.plist" ]; then
            INSTALLED_VERSION=$(plutil -p "\(installationPath)/Contents/Info.plist" | grep CFBundleShortVersionString | cut -d'"' -f4 2>/dev/null || echo "unknown")
            echo "Installation successful! Installed version: $INSTALLED_VERSION"
            
        # Set correct permissions
        echo "Setting correct permissions..."
        chmod -R 755 "\(installationPath)" || echo "Warning: Failed to set some permissions"
        
        # Remove quarantine attribute if present
        echo "Removing quarantine attributes..."
        xattr -d com.apple.quarantine "\(installationPath)" 2>/dev/null || echo "No quarantine attribute to remove"
        xattr -dr com.apple.quarantine "\(installationPath)" 2>/dev/null || echo "No quarantine attributes in contents to remove"
        
        # Verify the code signature is intact
        echo "Verifying code signature..."
        if codesign -v "\(installationPath)" 2>/dev/null; then
            echo "Code signature is valid"
        else
            echo "Warning: Code signature verification failed"
        fi
            
            # Clean up backup after successful installation
            if [ -n "$BACKUP_PATH" ] && [ -d "$BACKUP_PATH" ]; then
                echo "Cleaning up backup..."
                rm -rf "$BACKUP_PATH" || echo "Warning: Failed to clean up backup"
            fi
            
            # Clean up temporary files
            echo "Cleaning up temporary files..."
            rm -rf "$(dirname "\(newAppPath)")" || echo "Warning: Failed to clean up temporary files"
            
            # Relaunch the app from /Applications
            echo "Relaunching Slate from /Applications..."
            sleep 2
            
            # Method 1: Try using 'open' command (preferred)
            echo "Method 1: Attempting to launch with 'open' command..."
            if open "\(installationPath)" 2>/dev/null; then
                echo "Open command executed successfully"
                sleep 3
                
                # Verify the app actually started
                NEW_PID=$(pgrep -f "\(installationPath)" | head -1)
                if [ -n "$NEW_PID" ]; then
                    echo "SUCCESS: Slate is now running with PID $NEW_PID"
                    echo "Update completed successfully at $(date)"
                    exit 0
                else
                    echo "Warning: Open command succeeded but app not detected running"
                fi
            else
                echo "Open command failed, trying alternative methods..."
            fi
            
        # Method 2: Try direct executable launch
        echo "Method 2: Trying direct executable launch..."
        nohup "\(installationPath)/Contents/MacOS/Slate" > /dev/null 2>&1 &
        EXEC_PID=$!
        if [ $? -eq 0 ]; then
            echo "Direct executable launched with PID $EXEC_PID"
            sleep 3
                
                # Check if it's still running
                if kill -0 $EXEC_PID 2>/dev/null; then
                    echo "SUCCESS: Slate is running via direct executable (PID $EXEC_PID)"
                    echo "Update completed successfully at $(date)"
                    exit 0
                else
                    echo "Direct executable launch failed"
                fi
            else
                echo "Direct executable launch command failed"
            fi
            
            # Method 3: Last resort - try launching with full path specification
            echo "Method 3: Last resort launch attempt..."
            cd /Applications && nohup ./Slate.app/Contents/MacOS/Slate > /dev/null 2>&1 &
            FINAL_PID=$!
            sleep 3
            
            if kill -0 $FINAL_PID 2>/dev/null; then
                echo "SUCCESS: Slate launched via final method (PID $FINAL_PID)"
                echo "Update completed successfully at $(date)"
                exit 0
            else
                echo "ERROR: All launch methods failed"
                echo "Please manually launch Slate from /Applications/Slate.app"
                echo "Update installation completed but auto-restart failed at $(date)"
                exit 1
            fi
            
        else
            echo "ERROR: Installation verification failed!"
            # Restore backup if it exists
            if [ -n "$BACKUP_PATH" ] && [ -d "$BACKUP_PATH" ]; then
                echo "Restoring backup..."
                mv "$BACKUP_PATH" "\(installationPath)"
            fi
            exit 1
        fi
        
        echo "Script completed successfully"
        """
    }
    
    // MARK: - Progress UI
    
    private func showDownloadProgress(for version: String) {
        let progressWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 120),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        
        progressWindow.title = "Downloading Update"
        progressWindow.center()
        progressWindow.isReleasedWhenClosed = false
        
        let contentView = NSView(frame: progressWindow.contentRect(forFrameRect: progressWindow.frame))
        
        let label = NSTextField(labelWithString: "Downloading Slate \(version)...")
        label.frame = NSRect(x: 20, y: 70, width: 360, height: 20)
        label.alignment = .center
        
        let progressBar = NSProgressIndicator(frame: NSRect(x: 20, y: 40, width: 360, height: 20))
        progressBar.style = .bar
        progressBar.isIndeterminate = true
        progressBar.startAnimation(nil)
        
        contentView.addSubview(label)
        contentView.addSubview(progressBar)
        progressWindow.contentView = contentView
        
        progressWindow.makeKeyAndOrderFront(nil)
        self.downloadProgressWindow = progressWindow
    }
    
    private func hideDownloadProgress() {
        downloadProgressWindow?.close()
        downloadProgressWindow = nil
    }
}
