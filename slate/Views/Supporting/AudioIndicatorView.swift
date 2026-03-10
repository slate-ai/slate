//
//  AudioIndicatorView.swift
//  slate
//
//  Created by Kuldeep Kapade on 11/26/25.
//

import Foundation
import SwiftUI

/// A view that shows an animated speaker icon when audio is playing
struct AudioIndicatorView: View {
    let isPlaying: Bool
    var size: CGFloat = 12
    
    @State private var animationPhase: Int = 0
    
    var body: some View {
        if isPlaying {
            Image(systemName: speakerIcon)
                .font(.system(size: size, weight: .medium))
                .foregroundColor(.black)
                // .symbolEffect(.pulse, options: .repeating, value: animationPhase)
                // .onAppear {
                //     animationPhase += 1
                // }
        }
    }
    
    private var speakerIcon: String {
        "speaker.wave.2.fill"
    }
}

/// A convenience view for tab audio indicator
struct TabAudioIndicator: View {
    let tab: Tab
    @ObservedObject private var audioManager = AudioStateManager.shared
    
    private var isPlayingAudio: Bool {
        guard let uuid = tab.uuid else { return false }
        return audioManager.isPlaying(tabUUID: uuid)
    }
    
    var body: some View {
        AudioIndicatorView(isPlaying: isPlayingAudio, size: 10)
    }
}

/// A convenience view for session audio indicator
struct SessionAudioIndicator: View {
    let session: Session
    @ObservedObject private var audioManager = AudioStateManager.shared
    
    private var isPlayingAudio: Bool {
        return audioManager.isSessionPlaying(session: session)
    }
    
    var body: some View {
        AudioIndicatorView(isPlaying: isPlayingAudio, size: 11)
    }
}

#Preview {
    VStack(spacing: 20) {
        HStack {
            AudioIndicatorView(isPlaying: true, size: 12)
            Text("Playing Audio")
        }
        
        HStack {
            AudioIndicatorView(isPlaying: false, size: 12)
            Text("Not Playing")
        }
    }
    .padding()
}

