//
//  ZoomBar.swift
//  slate
//
//  Created by Kuldeep Kapade on 9/18/25.
//

import SwiftUI
import WebKit

// MARK: - Zoom Bar View
struct ZoomBar: View {
    @Binding var isVisible: Bool
    let zoomLevel: Double
    let onZoomIn: () -> Void
    let onZoomOut: () -> Void
    let onZoomReset: () -> Void
    let onClose: () -> Void
    
    var body: some View {
        HStack(spacing: 8) {
            // Zoom out button
            Button(action: onZoomOut) {
                Image(systemName: "minus.magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(.primary)
            }
            .buttonStyle(.plain)
            .frame(width: 24, height: 24)
            .background(Color.white.opacity(0.1))
            .cornerRadius(4)
            .help("Zoom Out (⌘-)")
            
            // Zoom level display
            Text("\(Int(zoomLevel * 100))%")
                .font(.system(size: 11))
                .foregroundColor(.primary)
                .frame(minWidth: 50)
                .onTapGesture {
                    onZoomReset()
                }
                .help("Click to reset zoom (⌘0)")
            
            // Zoom in button
            Button(action: onZoomIn) {
                Image(systemName: "plus.magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(.primary)
            }
            .buttonStyle(.plain)
            .frame(width: 24, height: 24)
            .background(Color.white.opacity(0.1))
            .cornerRadius(4)
            .help("Zoom In (⌘+)")
            
            // Close button
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .frame(width: 20, height: 20)
            .help("Close")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.thinMaterial)
        .cornerRadius(8)
        .onAppear {
            // Auto-hide after 3 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    isVisible = false
                }
            }
        }
    }
}

// MARK: - Zoom Manager
@MainActor
class ZoomManager: ObservableObject {
    @Published var isVisible: Bool = false
    @Published var zoomLevel: Double = 1.0
    
    private weak var webView: WKWebView?
    private var hideTimer: Timer?
    
    // Zoom levels: 50%, 67%, 75%, 80%, 90%, 100%, 110%, 125%, 150%, 175%, 200%, 250%, 300%
    private let zoomLevels: [Double] = [0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
    private let defaultZoomLevel: Double = 1.0
    
    func setWebView(_ webView: WKWebView?) {
        self.webView = webView
        // Get current zoom level from webView
        if let webView = webView {
            zoomLevel = webView.pageZoom
        }
    }
    
    func showZoomBar() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isVisible = true
        }
        
        // Cancel any existing timer
        hideTimer?.invalidate()
        
        // Auto-hide after 3 seconds
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { _ in
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: 0.25)) {
                    self.isVisible = false
                }
            }
        }
    }
    
    func hideZoomBar() {
        hideTimer?.invalidate()
        withAnimation(.easeInOut(duration: 0.25)) {
            isVisible = false
        }
    }
    
    func zoomIn() {
        guard let webView = webView else { return }
        
        // Find the next larger zoom level
        if let currentIndex = zoomLevels.firstIndex(where: { abs($0 - zoomLevel) < 0.01 }) {
            let nextIndex = min(currentIndex + 1, zoomLevels.count - 1)
            setZoomLevel(zoomLevels[nextIndex])
        } else {
            // Current zoom is not in our predefined levels, find the next larger one
            if let nextLevel = zoomLevels.first(where: { $0 > zoomLevel }) {
                setZoomLevel(nextLevel)
            } else {
                // Already at maximum
                setZoomLevel(zoomLevels.last ?? 3.0)
            }
        }
    }
    
    func zoomOut() {
        guard let webView = webView else { return }
        
        // Find the next smaller zoom level
        if let currentIndex = zoomLevels.firstIndex(where: { abs($0 - zoomLevel) < 0.01 }) {
            let nextIndex = max(currentIndex - 1, 0)
            setZoomLevel(zoomLevels[nextIndex])
        } else {
            // Current zoom is not in our predefined levels, find the next smaller one
            if let nextLevel = zoomLevels.last(where: { $0 < zoomLevel }) {
                setZoomLevel(nextLevel)
            } else {
                // Already at minimum
                setZoomLevel(zoomLevels.first ?? 0.5)
            }
        }
    }
    
    func resetZoom() {
        setZoomLevel(defaultZoomLevel)
    }
    
    private func setZoomLevel(_ level: Double) {
        guard let webView = webView else { return }
        
        zoomLevel = level
        webView.pageZoom = level
        
        // Show zoom bar to indicate the change
        showZoomBar()
    }
}
