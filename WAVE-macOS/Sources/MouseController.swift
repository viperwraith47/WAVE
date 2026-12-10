import Foundation
import CoreGraphics
import ApplicationServices
import AppKit

/// Controls mouse cursor and simulates clicks/drags using CGEvent
final class MouseController {
    
    // MARK: - Properties
    
    private let screenWidth: CGFloat
    private let screenHeight: CGFloat
    private var isDragging = false
    private var dragStartPosition: CGPoint = .zero
    private var lastMousePosition: CGPoint = .zero
    
    // Smoothing
    private var smoothedPosition: CGPoint = .zero
    private var smoothingFactor: CGFloat = 0.3
    
    // Cursor visibility
    private var cursorVisible = false
    
    // Accessibility permission check
    private var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }
    
    // Public read-only access to dragging state
    var isCurrentlyDragging: Bool {
        isDragging
    }
    
    // MARK: - Initialization
    
    init() {
        // Get main screen dimensions
        if let screen = NSScreen.main {
            let frame = screen.frame
            screenWidth = frame.width
            screenHeight = frame.height
        } else {
            screenWidth = 1920
            screenHeight = 1080
        }
        
        smoothedPosition = CGPoint(x: screenWidth / 2, y: screenHeight / 2)
        lastMousePosition = smoothedPosition
    }
    
    // MARK: - Public Methods
    
    /// Move cursor to normalized position (0-1, origin top-left)
    func moveCursor(to normalizedPosition: CGPoint) {
        // Convert normalized (0-1) to screen coordinates
        let targetX = normalizedPosition.x * screenWidth
        let targetY = normalizedPosition.y * screenHeight
        
        // Apply smoothing (EMA)
        smoothedPosition.x = smoothedPosition.x + (targetX - smoothedPosition.x) * smoothingFactor
        smoothedPosition.y = smoothedPosition.y + (targetY - smoothedPosition.y) * smoothingFactor
        
        // Clamp to screen bounds with small margin
        let margin: CGFloat = 1
        smoothedPosition.x = max(margin, min(screenWidth - margin, smoothedPosition.x))
        smoothedPosition.y = max(margin, min(screenHeight - margin, smoothedPosition.y))
        
        // Move mouse cursor
        moveMouse(to: smoothedPosition)
        lastMousePosition = smoothedPosition
    }
    
    /// Set cursor visibility
    func setCursorVisible(_ visible: Bool) {
        cursorVisible = visible
        // Note: We can't easily hide system cursor, but we can track visibility state
        // for the floating overlay
    }
    
    var isCursorVisible: Bool {
        cursorVisible
    }
    
    /// Simulate left click at current cursor position
    func leftClick() {
        guard hasAccessibilityPermission else {
            print("[MouseController] Accessibility permission required for click")
            requestAccessibilityPermission()
            return
        }
        
        let position = getCurrentMousePosition()
        
        // Create mouse down event
        let mouseDown = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: position, mouseButton: .left)
        mouseDown?.post(tap: .cghidEventTap)
        
        // Small delay
        Thread.sleep(forTimeInterval: 0.01)
        
        // Create mouse up event
        let mouseUp = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: position, mouseButton: .left)
        mouseUp?.post(tap: .cghidEventTap)
    }
    
    /// Start drag operation
    func startDrag() {
        guard hasAccessibilityPermission else {
            print("[MouseController] Accessibility permission required for drag")
            requestAccessibilityPermission()
            return
        }
        
        if !isDragging {
            isDragging = true
            dragStartPosition = getCurrentMousePosition()
            
            // Mouse down to start drag
            let mouseDown = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: dragStartPosition, mouseButton: .left)
            mouseDown?.post(tap: .cghidEventTap)
        }
    }
    
    /// Update drag position (scroll based on vertical movement)
    func updateDrag(to normalizedPosition: CGPoint) {
        guard isDragging && hasAccessibilityPermission else { return }
        
        let currentPosition = CGPoint(
            x: normalizedPosition.x * screenWidth,
            y: normalizedPosition.y * screenHeight
        )
        
        // Calculate vertical delta from drag start
        let deltaY = currentPosition.y - dragStartPosition.y
        
        // Scroll based on vertical movement (inverted: moving up scrolls up)
        if abs(deltaY) > 3 {
            let scrollAmount = Int(-deltaY * 0.5) // Adjust sensitivity
            
            let scrollEvent = CGEvent(
                scrollWheelEvent2Source: nil,
                units: .pixel,
                wheelCount: 1,
                wheel1: Int32(scrollAmount),
                wheel2: 0,
                wheel3: 0
            )
            scrollEvent?.post(tap: .cghidEventTap)
            
            // Update drag start position for continuous scrolling
            dragStartPosition = currentPosition
        }
        
        // Also move the mouse cursor during drag
        moveMouse(to: currentPosition)
    }
    
    /// End drag operation
    func endDrag() {
        guard isDragging && hasAccessibilityPermission else { return }
        
        let position = getCurrentMousePosition()
        
        // Mouse up to end drag
        let mouseUp = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: position, mouseButton: .left)
        mouseUp?.post(tap: .cghidEventTap)
        
        isDragging = false
    }
    
    /// Simulate Enter key press
    func pressEnter() {
        guard hasAccessibilityPermission else {
            print("[MouseController] Accessibility permission required for key press")
            requestAccessibilityPermission()
            return
        }
        
        // Key down
        let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 0x24, keyDown: true) // 0x24 = Enter
        keyDown?.post(tap: .cghidEventTap)
        
        // Small delay
        Thread.sleep(forTimeInterval: 0.01)
        
        // Key up
        let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 0x24, keyDown: false)
        keyUp?.post(tap: .cghidEventTap)
    }
    
    /// Simulate scroll up
    func scrollUp(amount: Int = 300) {
        guard hasAccessibilityPermission else {
            requestAccessibilityPermission()
            return
        }
        
        let scrollEvent = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 1,
            wheel1: Int32(-amount), // Negative = scroll up
            wheel2: 0,
            wheel3: 0
        )
        scrollEvent?.post(tap: .cghidEventTap)
    }
    
    /// Get current mouse position
    func getCurrentMousePosition() -> CGPoint {
        // Use CGEventGetLocation for current position
        let event = CGEvent(source: nil)
        return event?.location ?? lastMousePosition
    }
    
    /// Set smoothing factor (0-1, lower = smoother)
    func setSmoothingFactor(_ factor: CGFloat) {
        smoothingFactor = max(0.01, min(1.0, factor))
    }
    
    // MARK: - Private Methods
    
    private func moveMouse(to position: CGPoint) {
        let moveEvent = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: position, mouseButton: .left)
        moveEvent?.post(tap: .cghidEventTap)
    }
    
    private func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}

// MARK: - Accessibility Helper

extension MouseController {
    /// Check if app has accessibility permissions
    static func checkAccessibilityPermission() -> Bool {
        return AXIsProcessTrusted()
    }
    
    /// Request accessibility permission with prompt
    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}