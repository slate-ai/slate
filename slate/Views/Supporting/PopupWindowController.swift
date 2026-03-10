//
//  PopupWindowController.swift
//  slate
//
//  Created by Kuldeep Kapade on 6/26/25.
//

import Cocoa
import WebKit

class PopupWindowController: NSWindowController {
    private let webView: WKWebView
    private let onClose: (() -> Void)?
    private var urlObserver: NSKeyValueObservation?
    private var titleObserver: NSKeyValueObservation?
    
    init(webView: WKWebView, onClose: (() -> Void)? = nil) {
        self.webView = webView
        self.onClose = onClose
        
        // Create a window with a title bar
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        
        // Configure window appearance
        window.title = "Loading..."
        window.center()
        window.isReleasedWhenClosed = false
        window.level = .floating
        
        super.init(window: window)
        
        setupWebView()
        setupObservers()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        urlObserver?.invalidate()
        titleObserver?.invalidate()
    }
    
    private func setupWebView() {
        guard let window = window else { return }
        
        // Create a container view with title bar
        let containerView = NSView()
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        
        // Create title bar with URL
        let titleBar = NSView()
        titleBar.wantsLayer = true
        titleBar.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        
        let titleLabel = NSTextField(labelWithString: "Loading...")
        titleLabel.font = NSFont.systemFont(ofSize: 12)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.isEditable = false
        titleLabel.isBordered = false
        titleLabel.backgroundColor = .clear
        // Ensure long URLs don't expand the window width
        titleLabel.cell?.truncatesLastVisibleLine = true
        titleLabel.cell?.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        
        let closeButton = NSButton(title: "✕", target: self, action: #selector(closePopup))
        closeButton.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        closeButton.isBordered = false
        closeButton.wantsLayer = true
        closeButton.layer?.backgroundColor = NSColor.clear.cgColor
        
        // Layout title bar
        titleBar.addSubview(titleLabel)
        titleBar.addSubview(closeButton)
        
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -8),
            
            closeButton.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -8),
            closeButton.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 24),
            closeButton.heightAnchor.constraint(equalToConstant: 24)
        ])
        
        // Layout container
        containerView.addSubview(titleBar)
        containerView.addSubview(webView)
        
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        webView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            titleBar.topAnchor.constraint(equalTo: containerView.topAnchor),
            titleBar.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            titleBar.heightAnchor.constraint(equalToConstant: 32),
            
            webView.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        window.contentView = containerView
        
        // Store references for observers
        self.titleLabel = titleLabel
    }
    
    private var titleLabel: NSTextField?
    
    private func setupObservers() {
        // Observe URL changes
        urlObserver = webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                self?.refresh()
            }
        }
        
        // Observe title changes
        titleObserver = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                self?.refresh()
            }
        }
    }
    
    func refresh() {
        guard let titleLabel = titleLabel else { return }
        
        // Update URL label text
        if let url = webView.url?.absoluteString, !url.isEmpty {
            titleLabel.stringValue = url
        } else if let title = webView.title, !title.isEmpty {
            titleLabel.stringValue = title
        } else {
            titleLabel.stringValue = "Loading..."
        }
        
        // Update actual window title (prefer page title; fallback to host or Loading...)
        if let title = webView.title, !title.isEmpty {
            window?.title = title
        } else if let urlString = webView.url?.absoluteString, let host = URL(string: urlString)?.host {
            window?.title = host
        } else {
            window?.title = "Loading..."
        }
    }
    
    @objc private func closePopup() {
        onClose?()
        close()
    }
    
    func show() {
        window?.makeKeyAndOrderFront(nil)
    }
    
    override func close() {
        super.close()
        onClose?()
    }

    // Apply sizing and placement hints coming from window.open features
    func applyWindowFeatures(size: NSSize?, origin: NSPoint?, allowsResizing: Bool) {
        guard let window = window else { return }
        if allowsResizing {
            window.styleMask.insert(.resizable)
        } else {
            window.styleMask.remove(.resizable)
        }
        window.minSize = NSSize(width: 400, height: 300)
        if let size = size {
            var frame = window.frame
            frame.size = size
            if let origin = origin { frame.origin = origin }
            window.setFrame(frame, display: true, animate: false)
        } else if let origin = origin {
            var frame = window.frame
            frame.origin = origin
            window.setFrame(frame, display: true, animate: false)
        }
    }
}
