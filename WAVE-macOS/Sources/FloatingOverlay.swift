import Foundation
import AppKit
import CoreGraphics

/// Floating overlay window showing current gesture
final class FloatingOverlay {
    
    // MARK: - Properties
    
    private var window: NSPanel?
    private var gestureIconView: NSImageView?
    private var gestureNameLabel: NSTextField?
    private var gestureDescriptionLabel: NSTextField?
    private var confidenceBar: NSProgressIndicator?
    private var confidenceLabel: NSTextField?
    
    private let windowWidth: CGFloat = 220
    private let windowHeight: CGFloat = 140
    
    // Animation
    private var hideTimer: Timer?
    
    // MARK: - Initialization
    
    init() {
        setupWindow()
    }
    
    // MARK: - Public Methods
    
    /// Show the overlay with gesture info
    func showGesture(_ gesture: GestureRecognizer.GestureType, confidence: Float, description: String) {
        DispatchQueue.main.async { [weak self] in
            self?.updateUI(gesture: gesture, confidence: confidence, description: description)
            self?.show()
        }
    }
    
    /// Hide the overlay
    func hide() {
        DispatchQueue.main.async { [weak self] in
            self?.window?.orderOut(nil)
            self?.hideTimer?.invalidate()
            self?.hideTimer = nil
        }
    }
    
    /// Show overlay temporarily (auto-hide after delay)
    func showTemporary(_ gesture: GestureRecognizer.GestureType, confidence: Float, description: String, duration: TimeInterval = 2.0) {
        showGesture(gesture, confidence: confidence, description: description)
        
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.hide()
        }
    }
    
    /// Update position to follow mouse cursor
    func updatePosition(near point: CGPoint) {
        guard let window = window else { return }
        
        // Position near cursor but offset so it doesn't obscure
        let offsetX: CGFloat = 30
        let offsetY: CGFloat = -windowHeight - 10
        
        var newOrigin = CGPoint(x: point.x + offsetX, y: point.y + offsetY)
        
        // Keep on screen
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            
            // Adjust X
            if newOrigin.x + windowWidth > screenFrame.maxX {
                newOrigin.x = screenFrame.maxX - windowWidth - 10
            }
            if newOrigin.x < screenFrame.minX {
                newOrigin.x = screenFrame.minX + 10
            }
            
            // Adjust Y
            if newOrigin.y < screenFrame.minY {
                newOrigin.y = screenFrame.minY + 10
            }
            if newOrigin.y + windowHeight > screenFrame.maxY {
                newOrigin.y = screenFrame.maxY - windowHeight - 10
            }
        }
        
        window.setFrameOrigin(newOrigin)
    }
    
    /// Set overlay visibility
    var isVisible: Bool {
        window?.isVisible ?? false
    }
    
    // MARK: - Private Methods
    
    private func setupWindow() {
        // Create floating panel
        let contentRect = NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        
        window = NSPanel(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .hudWindow],
            backing: .buffered,
            defer: false
        )
        
        guard let window = window else { return }
        
        // Window configuration
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = NSColor.clear
        window.hasShadow = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.worksWhenModal = true
        
        // Content view with rounded background
        let contentView = NSView(frame: contentRect)
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = NSColor(white: 0.06, alpha: 0.95).cgColor
        contentView.layer?.cornerRadius = 12
        contentView.layer?.borderWidth = 1
        contentView.layer?.borderColor = NSColor.white.withAlphaComponent(0.09).cgColor
        contentView.layer?.shadowColor = NSColor.black.cgColor
        contentView.layer?.shadowOpacity = 0.3
        contentView.layer?.shadowRadius = 16
        contentView.layer?.shadowOffset = CGSize(width: 0, height: 8)
        
        // Add blur effect
        let visualEffectView = NSVisualEffectView(frame: contentRect)
        visualEffectView.material = .hudWindow
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active
        visualEffectView.wantsLayer = true
        visualEffectView.layer?.cornerRadius = 12
        visualEffectView.layer?.masksToBounds = true
        contentView.addSubview(visualEffectView, positioned: .below, relativeTo: nil)
        
        window.contentView = contentView
        
        // Layout UI elements
        setupUI(in: contentView)
        
        // Initially hidden
        window.orderOut(nil)
    }
    
    private func setupUI(in container: NSView) {
        let padding: CGFloat = 16
        let iconSize: CGFloat = 48
        let spacing: CGFloat = 12
        
        // Gesture Icon
        let iconView = NSImageView(frame: NSRect(x: padding, y: container.bounds.height - padding - iconSize, width: iconSize, height: iconSize))
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.contentTintColor = NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0) // accent color
        container.addSubview(iconView)
        gestureIconView = iconView
        
        // Gesture Name
        let nameLabel = NSTextField(labelWithString: "—")
        nameLabel.font = NSFont.systemFont(ofSize: 18, weight: .semibold)
        nameLabel.textColor = NSColor.white
        nameLabel.alignment = .left
        nameLabel.frame = NSRect(
            x: padding + iconSize + spacing,
            y: container.bounds.height - padding - 28,
            width: container.bounds.width - padding * 2 - iconSize - spacing,
            height: 24
        )
        nameLabel.autoresizingMask = [.width]
        container.addSubview(nameLabel)
        gestureNameLabel = nameLabel
        
        // Gesture Description
        let descLabel = NSTextField(labelWithString: "No hand detected")
        descLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        descLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        descLabel.alignment = .left
        descLabel.frame = NSRect(
            x: padding + iconSize + spacing,
            y: container.bounds.height - padding - 50,
            width: container.bounds.width - padding * 2 - iconSize - spacing,
            height: 18
        )
        descLabel.autoresizingMask = [.width]
        container.addSubview(descLabel)
        gestureDescriptionLabel = descLabel
        
        // Confidence Bar
        let barWidth = container.bounds.width - padding * 2
        let barHeight: CGFloat = 6
        let barY: CGFloat = padding + 8
        
        let progressBar = NSProgressIndicator(frame: NSRect(x: padding, y: barY, width: barWidth, height: barHeight))
        progressBar.style = .bar
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 100
        progressBar.doubleValue = 0
        progressBar.controlTint = .blueControlTint
        progressBar.controlSize = .small
        container.addSubview(progressBar)
        confidenceBar = progressBar
        
        // Confidence Label
        let confLabel = NSTextField(labelWithString: "0%")
        confLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        confLabel.textColor = NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0)
        confLabel.alignment = .right
        confLabel.frame = NSRect(
            x: container.bounds.width - padding - 50,
            y: barY + barHeight + 2,
            width: 44,
            height: 14
        )
        confLabel.autoresizingMask = [.minXMargin]
        container.addSubview(confLabel)
        confidenceLabel = confLabel
    }
    
    private func updateUI(gesture: GestureRecognizer.GestureType, confidence: Float, description: String) {
        // Update icon
        if let iconView = gestureIconView {
            let symbolName = gesture.systemImage
            if let symbolImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
                symbolImage.isTemplate = true
                iconView.image = symbolImage
            }
        }
        
        // Update name
        gestureNameLabel?.stringValue = gesture.displayName
        
        // Update description
        gestureDescriptionLabel?.stringValue = description
        
        // Update confidence
        let confPercent = Int(confidence * 100)
        confidenceBar?.doubleValue = Double(confPercent)
        confidenceLabel?.stringValue = "\(confPercent)%"
        
        // Color based on confidence
        let accentColor = NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0)
        let successColor = NSColor(red: 0.30, green: 0.72, blue: 0.51, alpha: 1.0)
        
        if confidence > 0.8 {
            confidenceLabel?.textColor = successColor
            confidenceBar?.controlTint = .blueControlTint // Use default but we'll customize
        } else {
            confidenceLabel?.textColor = accentColor
        }
    }
    
    private func show() {
        guard let window = window else { return }
        
        // Position near mouse cursor
        let mouseLocation = NSEvent.mouseLocation
        updatePosition(near: mouseLocation)
        
        // Animate in
        window.alphaValue = 0
        window.orderFront(nil)
        
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 1
        }
    }
}