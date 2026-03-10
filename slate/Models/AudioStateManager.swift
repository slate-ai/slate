//
//  AudioStateManager.swift
//  slate
//
//  Created by Kuldeep Kapade on 11/26/25.
//

import Foundation
import SwiftUI
import Combine

/// Manages audio playback state for tabs across the application
final class AudioStateManager: ObservableObject {
    static let shared = AudioStateManager()
    
    /// Set of tab UUIDs that are currently playing audio
    @Published private(set) var tabsPlayingAudio: Set<String> = []
    
    private init() {}
    
    /// Mark a tab as playing audio
    func setPlaying(tabUUID: String) {
        DispatchQueue.main.async {
            if !self.tabsPlayingAudio.contains(tabUUID) {
                self.tabsPlayingAudio.insert(tabUUID)
            }
        }
    }
    
    /// Mark a tab as not playing audio
    func setStopped(tabUUID: String) {
        DispatchQueue.main.async {
            self.tabsPlayingAudio.remove(tabUUID)
        }
    }
    
    /// Check if a specific tab is playing audio
    func isPlaying(tabUUID: String) -> Bool {
        return tabsPlayingAudio.contains(tabUUID)
    }
    
    /// Check if any tab in a session is playing audio
    func isSessionPlaying(session: Session) -> Bool {
        for tab in session.tabs {
            if let uuid = tab.uuid, tabsPlayingAudio.contains(uuid) {
                return true
            }
        }
        return false
    }
    
    /// Remove a tab from tracking (e.g., when tab is closed)
    func removeTab(tabUUID: String) {
        DispatchQueue.main.async {
            self.tabsPlayingAudio.remove(tabUUID)
        }
    }
}

