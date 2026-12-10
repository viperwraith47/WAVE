import Foundation
import AppKit
import SwiftUI

/// Manages the menu bar item and popover
final class MenuBarController: ObservableObject {
    
    // MARK: - Properties
    
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var hostingView: NSHostingView<MenuBarView>?
    
    // Callbacks
    var onStartCamera: (() -> Void)?
    var onStopCamera: (() -> Void)?
    var onToggleCamera: (() -> Void)?
    var onCalibrate: (() -> Void)?
    var onToggleWaveMode: (() -> Void)?
    var onSensitivityChanged: ((Double) -> Void)?
    var onQuit: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    
    // State - using @Published for SwiftUI observation
    @Published var isCameraRunning = false
    @Published var sensitivity: Double = 0.5
    @Published var isWaveModeActive = false
    @Published var isCalibrated = false
    @Published var handScale: Double = 1.0
    @Published var currentGesture: String = "—"
    @Published var gestureConfidence: Double = 0
    @Published var fps: Int = 0
    @Published var handConfidence: Double = 0
    
    // MARK: - Initialization
    
    init() {
        setupStatusItem()
        setupPopover()
    }
    
    // MARK: - Public Methods
    
    /// Update camera running state
    func setCameraRunning(_ running: Bool) {
        DispatchQueue.main.async {
            self.isCameraRunning = running
            self.updateStatusItem()
        }
    }
    
    /// Update sensitivity
    func setSensitivity(_ value: Double) {
        DispatchQueue.main.async {
            self.sensitivity = value
        }
    }
    
    /// Update wave mode state
    func setWaveModeActive(_ active: Bool) {
        DispatchQueue.main.async {
            self.isWaveModeActive = active
        }
    }
    
    /// Update calibration state
    func setCalibrated(_ calibrated: Bool, handScale: Double = 1.0) {
        DispatchQueue.main.async {
            self.isCalibrated = calibrated
            self.handScale = handScale
        }
    }
    
    /// Update current gesture
    func setCurrentGesture(_ gesture: String, confidence: Double) {
        DispatchQueue.main.async {
            self.currentGesture = gesture
            self.gestureConfidence = confidence
        }
    }
    
    /// Update FPS
    func setFPS(_ fps: Int) {
        DispatchQueue.main.async {
            self.fps = fps
        }
    }
    
    /// Update hand detection confidence
    func setHandConfidence(_ confidence: Double) {
        DispatchQueue.main.async {
            self.handConfidence = confidence
        }
    }
    
    /// Show popover
    func showPopover() {
        guard let statusItem = statusItem, let popover = popover else { return }
        
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: statusItem.button!.bounds, of: statusItem.button!, preferredEdge: .minY)
        }
    }
    
    /// Hide popover
    func hidePopover() {
        popover?.performClose(nil)
    }
    
    // MARK: - Private Methods
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        guard let button = statusItem?.button else { return }

        // Set custom WAVE logo icon
        let icon = createWaveLogoImage(size: 18)
        icon.isTemplate = false
        button.image = icon
        button.imagePosition = .imageOnly

        // Set action
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        // Tooltip
        button.toolTip = "WAVE - Gesture Control"

        updateStatusItem()
    }
    
    private func setupPopover() {
        popover = NSPopover()
        popover?.behavior = .transient
        popover?.animates = true
        popover?.contentSize = NSSize(width: 280, height: 420)
        
        let menuBarView = MenuBarView(controller: self)
        hostingView = NSHostingView(rootView: menuBarView)
        hostingView?.frame = NSRect(x: 0, y: 0, width: 280, height: 420)
        
        popover?.contentViewController = NSViewController()
        popover?.contentViewController?.view = hostingView!
    }
    
    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }

        // Use custom logo with color variation based on state
        let color = isCameraRunning ? NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0) : NSColor.labelColor
        let icon = createWaveLogoImage(size: 18, color: color)
        button.image = icon
    }
    
    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent!
        
        if event.type == .rightMouseUp {
            // Right click - show context menu
            showContextMenu()
        } else {
            // Left click - toggle popover
            showPopover()
        }
    }
    
    private func showContextMenu() {
        let menu = NSMenu()
        
        // Camera toggle
        let cameraItem = NSMenuItem(
            title: isCameraRunning ? "Stop Camera" : "Start Camera",
            action: #selector(toggleCameraFromMenu),
            keyEquivalent: ""
        )
        cameraItem.target = self
        menu.addItem(cameraItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Calibrate
        let calibrateItem = NSMenuItem(title: "Calibrate", action: #selector(calibrateFromMenu), keyEquivalent: "")
        calibrateItem.target = self
        menu.addItem(calibrateItem)
        
        // Wave Mode
        let waveItem = NSMenuItem(
            title: isWaveModeActive ? "Disable Wave Mode" : "Enable Wave Mode",
            action: #selector(toggleWaveModeFromMenu),
            keyEquivalent: ""
        )
        waveItem.target = self
        menu.addItem(waveItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Settings
        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Quit
        let quitItem = NSMenuItem(title: "Quit WAVE", action: #selector(quitFromMenu), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }
    
    @objc private func toggleCameraFromMenu() {
        onToggleCamera?()
    }
    
    @objc private func calibrateFromMenu() {
        onCalibrate?()
    }
    
    @objc private func toggleWaveModeFromMenu() {
        onToggleWaveMode?()
    }
    
    @objc private func openSettingsFromMenu() {
        onOpenSettings?()
    }
    
    @objc private func quitFromMenu() {
        onQuit?()
    }
}

// MARK: - Custom Logo Helper

/// Creates a custom WAVE logo NSImage
private func createWaveLogoImage(size: CGFloat, color: NSColor = NSColor(red: 0.37, green: 0.42, blue: 0.82, alpha: 1.0)) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    color.set()

    let margin = size * 0.15
    let centerX = size / 2
    let centerY = size / 2
    let waveAmplitude = size * 0.22
    let waveWidth = size * 0.7

    // Wave path - flowing gesture motion
    let wavePath = NSBezierPath()
    wavePath.move(to: NSPoint(x: margin, y: centerY))

    // First curve - up
    wavePath.curve(to: NSPoint(x: centerX - waveWidth * 0.15, y: centerY - waveAmplitude),
                   controlPoint1: NSPoint(x: margin + waveWidth * 0.2, y: centerY),
                   controlPoint2: NSPoint(x: centerX - waveWidth * 0.35, y: centerY - waveAmplitude * 0.3))

    // Second curve - down through center
    wavePath.curve(to: NSPoint(x: centerX + waveWidth * 0.15, y: centerY + waveAmplitude * 0.6),
                   controlPoint1: NSPoint(x: centerX, y: centerY - waveAmplitude * 1.3),
                   controlPoint2: NSPoint(x: centerX, y: centerY + waveAmplitude * 0.3))

    // Third curve - up to right
    wavePath.curve(to: NSPoint(x: size - margin, y: centerY),
                   controlPoint1: NSPoint(x: centerX + waveWidth * 0.35, y: centerY + waveAmplitude * 0.9),
                   controlPoint2: NSPoint(x: size - margin - waveWidth * 0.2, y: centerY))

    wavePath.lineWidth = max(1, size * 0.035)
    wavePath.lineCapStyle = .round
    wavePath.lineJoinStyle = .round
    wavePath.stroke()

    // Index finger tip indicator - filled circle at the wave's first peak
    let fingerTipX = centerX - waveWidth * 0.15
    let fingerTipY = centerY - waveAmplitude
    let tipRadius = size * 0.035
    let tipPath = NSBezierPath(ovalIn: NSRect(x: fingerTipX - tipRadius, y: fingerTipY - tipRadius, width: tipRadius * 2, height: tipRadius * 2))
    tipPath.fill()

    // Subtle pulse ring around finger tip
    let pulseRadius = size * 0.085
    let pulsePath = NSBezierPath(ovalIn: NSRect(x: fingerTipX - pulseRadius, y: fingerTipY - pulseRadius, width: pulseRadius * 2, height: pulseRadius * 2))
    pulsePath.lineWidth = max(0.5, size * 0.012)
    color.withAlphaComponent(0.35).set()
    pulsePath.stroke()

    image.unlockFocus()
    return image
}

// MARK: - SwiftUI Menu Bar View

struct MenuBarView: View {
    @ObservedObject var controller: MenuBarController
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView
            
            Divider()
                .padding(.horizontal, 12)
            
            // Camera Control
            cameraControlView
            
            Divider()
                .padding(.horizontal, 12)
            
            // Status Indicators
            statusView
            
            Divider()
                .padding(.horizontal, 12)
            
            // Gesture Info
            gestureView
            
            Divider()
                .padding(.horizontal, 12)
            
            // Settings
            settingsView
            
            Divider()
                .padding(.horizontal, 12)
            
            // Footer
            footerView
        }
        .frame(width: 280)
        .background(Color(NSColor.windowBackgroundColor))
    }
    
    private var headerView: some View {
        HStack(spacing: 10) {
            // Custom WAVE Logo
            WaveLogoView(size: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("WAVE")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)

                Text("Gesture Control")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Status dot
            Circle()
                .fill(controller.isCameraRunning ? Color.green : Color.red)
                .frame(width: 8, height: 8)
                .shadow(color: controller.isCameraRunning ? Color.green.opacity(0.5) : Color.red.opacity(0.5), radius: 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
    
    private var cameraControlView: some View {
        VStack(spacing: 12) {
            // Start/Stop Button
            Button(action: {
                controller.onToggleCamera?()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: controller.isCameraRunning ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 18))
                    Text(controller.isCameraRunning ? "Stop Camera" : "Start Camera")
                        .font(.system(size: 14, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(controller.isCameraRunning ? Color.red.opacity(0.15) : Color.blue.opacity(0.15))
                .foregroundColor(controller.isCameraRunning ? Color.red : Color.blue)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            
            // Calibrate Button
            Button(action: {
                controller.onCalibrate?()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "scope")
                        .font(.system(size: 16))
                    Text("Calibrate Hand Scale")
                        .font(.system(size: 14, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.15))
                .foregroundColor(Color.orange)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(!controller.isCameraRunning)
            .opacity(controller.isCameraRunning ? 1.0 : 0.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var statusView: some View {
        VStack(spacing: 10) {
            HStack {
                Label("FPS", systemImage: "speedometer")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(controller.fps)")
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(.primary)
            }
            
            HStack {
                Label("Hand Confidence", systemImage: "hand.raised")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(controller.handConfidence * 100))%")
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(.primary)
            }
            
            HStack {
                Label("Calibrated", systemImage: controller.isCalibrated ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12))
                    .foregroundColor(controller.isCalibrated ? .green : .secondary)
                Spacer()
                if controller.isCalibrated {
                    Text("Scale: \(controller.handScale, specifier: "%.3f")")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                } else {
                    Text("Not calibrated")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            
            HStack {
                Label("Wave Mode", systemImage: controller.isWaveModeActive ? "waveform" : "waveform.path.ecg")
                    .font(.system(size: 12))
                    .foregroundColor(controller.isWaveModeActive ? .blue : .secondary)
                Spacer()
                Text(controller.isWaveModeActive ? "Active" : "Inactive")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(controller.isWaveModeActive ? .blue : .secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var gestureView: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Current Gesture")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
            }
            
            HStack(spacing: 12) {
                // Gesture Icon
                ZStack {
                    Circle()
                        .fill(Color(red: 0.37, green: 0.42, blue: 0.82).opacity(0.15))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: gestureIconName)
                        .font(.system(size: 22))
                        .foregroundColor(gestureIconColor)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(controller.currentGesture)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    // Confidence Bar
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.secondary.opacity(0.2))
                                .frame(height: 6)
                            
                            RoundedRectangle(cornerRadius: 3)
                                .fill(gestureConfidenceColor)
                                .frame(width: geometry.size.width * controller.gestureConfidence, height: 6)
                                .animation(.easeOut(duration: 0.1), value: controller.gestureConfidence)
                        }
                    }
                    .frame(height: 6)
                    
                    Text("\(Int(controller.gestureConfidence * 100))% confidence")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var settingsView: some View {
        VStack(spacing: 12) {
            // Sensitivity Slider
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Sensitivity", systemImage: "slider.horizontal.3")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(controller.sensitivity * 100))%")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(.primary)
                }
                
                Slider(value: Binding(
                    get: { controller.sensitivity },
                    set: { newValue in
                        controller.onSensitivityChanged?(newValue)
                    }
                ), in: 0.1...1.0, step: 0.05)
                .accentColor(Color(red: 0.37, green: 0.42, blue: 0.82))
            }
            
            // Wave Mode Toggle
            Toggle(isOn: Binding(
                get: { controller.isWaveModeActive },
                set: { _ in controller.onToggleWaveMode?() }
            )) {
                Label("Wave Mode", systemImage: "waveform")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var footerView: some View {
        HStack {
            Button("Settings...") {
                controller.onOpenSettings?()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            
            Spacer()
            
            Button("Quit") {
                controller.onQuit?()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
    
    private var gestureIconName: String {
        switch controller.currentGesture.lowercased() {
        case "open palm": return "hand.raised.fill"
        case "pinch": return "pinch"
        case "pinch + drag", "pinch drag": return "hand.draw"
        case "peace", "peace sign": return "peacesign"
        case "fist": return "hand.fist.fill"
        case "thumbs up": return "hand.thumbsup.fill"
        case "wave mode": return "waveform"
        default: return "hand.raised.slash"
        }
    }
    
    private var gestureIconColor: Color {
        let confidence = controller.gestureConfidence
        if confidence > 0.8 {
            return Color.green
        } else if confidence > 0.5 {
            return Color(red: 0.37, green: 0.42, blue: 0.82)
        } else {
            return Color.secondary
        }
    }
    
    private var gestureConfidenceColor: Color {
        if controller.gestureConfidence > 0.8 {
            return Color.green
        } else if controller.gestureConfidence > 0.5 {
            return Color(red: 0.37, green: 0.42, blue: 0.82)
        } else {
            return Color.orange
        }
    }
}

// MARK: - Custom WAVE Logo View

struct WaveLogoView: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            // Wave path - flowing gesture motion
            Path { path in
                let margin = size * 0.15
                let centerX = size / 2
                let centerY = size / 2
                let waveAmplitude = size * 0.22
                let waveWidth = size * 0.7

                // Start from left
                path.move(to: CGPoint(x: margin, y: centerY))

                // First curve - up
                path.addCurve(
                    to: CGPoint(x: centerX - waveWidth * 0.15, y: centerY - waveAmplitude),
                    control1: CGPoint(x: margin + waveWidth * 0.2, y: centerY),
                    control2: CGPoint(x: centerX - waveWidth * 0.35, y: centerY - waveAmplitude * 0.3)
                )

                // Second curve - down through center
                path.addCurve(
                    to: CGPoint(x: centerX + waveWidth * 0.15, y: centerY + waveAmplitude * 0.6),
                    control1: CGPoint(x: centerX, y: centerY - waveAmplitude * 1.3),
                    control2: CGPoint(x: centerX, y: centerY + waveAmplitude * 0.3)
                )

                // Third curve - up to right
                path.addCurve(
                    to: CGPoint(x: size - margin, y: centerY),
                    control1: CGPoint(x: centerX + waveWidth * 0.35, y: centerY + waveAmplitude * 0.9),
                    control2: CGPoint(x: size - margin - waveWidth * 0.2, y: centerY)
                )
            }
            .stroke(Color(red: 0.37, green: 0.42, blue: 0.82), style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round, lineJoin: .round))

            // Index finger tip indicator - filled circle at the wave's first peak
            let fingerTipX = size / 2 - size * 0.7 * 0.15
            let fingerTipY = size / 2 - size * 0.22
            let tipRadius = size * 0.035
            Circle()
                .fill(Color(red: 0.37, green: 0.42, blue: 0.82))
                .frame(width: tipRadius * 2, height: tipRadius * 2)
                .position(x: fingerTipX, y: fingerTipY)

            // Subtle pulse ring around finger tip
            let pulseRadius = size * 0.085
            Circle()
                .stroke(Color(red: 0.37, green: 0.42, blue: 0.82).opacity(0.35), lineWidth: size * 0.012)
                .frame(width: pulseRadius * 2, height: pulseRadius * 2)
                .position(x: fingerTipX, y: fingerTipY)
        }
        .frame(width: size, height: size)
    }
}