import Foundation
import AppKit
import SwiftUI
import CoreMedia

/// Main application delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    
    // MARK: - Properties
    
    private var menuBarController: MenuBarController!
    private var cameraManager: CameraManager!
    private var handTracker: HandTracker!
    private var gestureRecognizer: GestureRecognizer!
    private var mouseController: MouseController!
    private var floatingOverlay: FloatingOverlay!
    private var permissionsManager: PermissionsManager!
    
    // State
    private var isRunning = false
    private var frameCount = 0
    private var lastFPSUpdate = Date()
    
    // Settings (persisted)
    private let settingsKey = "com.wave.settings"
    
    // MARK: - NSApplicationDelegate
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Prevent app from appearing in Dock
        NSApp.setActivationPolicy(.accessory)
        
        // Initialize components
        initializeComponents()
        
        // Setup callbacks
        setupCallbacks()
        
        // Show permission onboarding
        permissionsManager.showOnboardingIfNeeded { [weak self] in
            self?.startApplication()
        }
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        stopTracking()
        saveSettings()
    }
    
    // MARK: - Initialization
    
    private func initializeComponents() {
        // Initialize managers
        cameraManager = CameraManager()
        handTracker = HandTracker()
        gestureRecognizer = GestureRecognizer()
        mouseController = MouseController()
        floatingOverlay = FloatingOverlay()
        menuBarController = MenuBarController()
        permissionsManager = PermissionsManager.shared
        
        // Load settings
        loadSettings()
        
        // Apply settings to components
        applySettings()
    }
    
    private func setupCallbacks() {
        // Camera Manager
        cameraManager.onFrameCaptured = { [weak self] pixelBuffer, timestamp in
            self?.processFrame(pixelBuffer, timestamp: timestamp)
        }
        
        cameraManager.onSessionStarted = { [weak self] in
            self?.onCameraStarted()
        }
        
        cameraManager.onSessionStopped = { [weak self] in
            self?.onCameraStopped()
        }
        
        cameraManager.onError = { [weak self] error in
            self?.handleError(error, context: "Camera")
        }
        
        // Hand Tracker
        handTracker.onHandDetected = { [weak self] observations in
            self?.onHandDetected(observations)
        }
        
        handTracker.onError = { [weak self] error in
            self?.handleError(error, context: "Hand Tracker")
        }
        
        // Gesture Recognizer
        gestureRecognizer.onGestureRecognized = { [weak self] recognized in
            self?.onGestureRecognized(recognized)
        }
        
        gestureRecognizer.onGestureChanged = { [weak self] previous, current in
            self?.onGestureChanged(previous: previous, current: current)
        }
        
        gestureRecognizer.onWaveModeToggle = { [weak self] in
            self?.onWaveModeToggled()
        }
        
        gestureRecognizer.onCalibrationProgress = { [weak self] progress, samples in
            self?.onCalibrationProgress(progress: progress, samples: samples)
        }
        
        gestureRecognizer.onCalibrationComplete = { [weak self] success, handScale in
            self?.onCalibrationComplete(success: success, handScale: handScale)
        }
        
        // Menu Bar Controller
        menuBarController.onStartCamera = { [weak self] in
            self?.startCamera()
        }
        
        menuBarController.onStopCamera = { [weak self] in
            self?.stopCamera()
        }
        
        menuBarController.onToggleCamera = { [weak self] in
            self?.toggleCamera()
        }
        
        menuBarController.onCalibrate = { [weak self] in
            self?.startCalibration()
        }
        
        menuBarController.onToggleWaveMode = { [weak self] in
            self?.toggleWaveMode()
        }
        
        menuBarController.onSensitivityChanged = { [weak self] value in
            self?.setSensitivity(value)
        }
        
        menuBarController.onQuit = { [weak self] in
            self?.quit()
        }
        
        menuBarController.onOpenSettings = { [weak self] in
            self?.openSettings()
        }
        
        // Permissions Manager
        permissionsManager.onPermissionChanged = { [weak self] type, status in
            self?.onPermissionChanged(type: type, status: status)
        }
    }
    
    // MARK: - Application Logic
    
    private func startApplication() {
        // Start camera automatically after permissions
        startCamera()
    }
    
    private func startCamera() {
        cameraManager.startSession()
    }
    
    private func stopCamera() {
        cameraManager.stopSession()
    }
    
    private func toggleCamera() {
        if cameraManager.isRunning {
            stopCamera()
        } else {
            startCamera()
        }
    }
    
    private func startTracking() {
        isRunning = true
        frameCount = 0
        lastFPSUpdate = Date()
    }
    
    private func stopTracking() {
        isRunning = false
        cameraManager.stopSession()
        floatingOverlay.hide()
    }
    
    private func processFrame(_ pixelBuffer: CVPixelBuffer, timestamp: CMTime) {
        guard isRunning else { return }
        
        // Update FPS
        updateFPS()
        
        // Process with hand tracker
        handTracker.processFrame(pixelBuffer, timestamp: timestamp)
    }
    
    private func onHandDetected(_ observations: [HandObservation]) {
        guard let observation = observations.first else { return }
        
        // Update hand confidence
        let confidence = Double(observation.confidence)
        DispatchQueue.main.async { [weak self] in
            self?.menuBarController.setHandConfidence(confidence)
        }
        
        // Process with gesture recognizer
        let timestamp = Date().timeIntervalSince1970
        gestureRecognizer.processHand(observation, timestamp: timestamp)
        
        // Update cursor position if in move mode
        updateCursor(observation)
    }
    
    private func updateCursor(_ observation: HandObservation) {
        // Get index fingertip position (landmark 8)
        let indexTip = observation[8]
        
        // Check if we should track cursor (open palm or wave mode)
        let shouldTrack = gestureRecognizer.isWaveModeActive || gestureRecognizer.currentGestureType == .openPalm
        
        if shouldTrack {
            mouseController.setCursorVisible(true)
            floatingOverlay.updatePosition(near: mouseController.getCurrentMousePosition())
            mouseController.moveCursor(to: indexTip)
            
            // Show floating overlay
            if !floatingOverlay.isVisible {
                floatingOverlay.showGesture(
                    gestureRecognizer.currentGestureType,
                    confidence: observation.confidence,
                    description: gestureDescription(for: gestureRecognizer.currentGestureType)
                )
            }
        } else if gestureRecognizer.currentGestureType == .fist {
            mouseController.setCursorVisible(false)
            floatingOverlay.hide()
        }
    }
    
    private func onGestureRecognized(_ recognized: GestureRecognizer.RecognizedGesture) {
        let gesture = recognized.type
        let confidence = recognized.confidence
        let observation = recognized.handObservation
        
        DispatchQueue.main.async { [weak self] in
            self?.menuBarController.setCurrentGesture(gesture.displayName, confidence: Double(confidence))
            self?.floatingOverlay.showGesture(gesture, confidence: confidence, description: self?.gestureDescription(for: gesture) ?? "")
        }
        
        // Execute gesture action
        executeGestureAction(gesture, observation: observation)
    }
    
    private func onGestureChanged(previous: GestureRecognizer.GestureType, current: GestureRecognizer.GestureType) {
        // Handle gesture transitions
        if previous == .pinchDrag && current != .pinchDrag {
            mouseController.endDrag()
        }
        
        if current == .fist {
            mouseController.setCursorVisible(false)
            floatingOverlay.hide()
        }
    }
    
    private func executeGestureAction(_ gesture: GestureRecognizer.GestureType, observation: HandObservation) {
        switch gesture.action {
        case .move:
            // Handled in updateCursor
            break
            
        case .click:
            mouseController.leftClick()
            
        case .drag:
            if !mouseController.isCurrentlyDragging {
                mouseController.startDrag()
            }
            mouseController.updateDrag(to: observation[8])
            
        case .scrollUp:
            mouseController.scrollUp(amount: 300)
            
        case .pause:
            mouseController.setCursorVisible(false)
            floatingOverlay.hide()
            
        case .enter:
            mouseController.pressEnter()
            
        case .toggleWaveMode:
            // Handled in onWaveModeToggled
            break
            
        case .none:
            break
        }
    }
    
    private func onWaveModeToggled() {
        let isActive = gestureRecognizer.isWaveModeActive
        
        DispatchQueue.main.async { [weak self] in
            self?.menuBarController.setWaveModeActive(isActive)
        }
        
        // Update floating overlay
        if isActive {
            floatingOverlay.showGesture(.waveMode, confidence: 1.0, description: "Wave mode activated - continuous tracking")
        } else {
            floatingOverlay.showGesture(.waveMode, confidence: 1.0, description: "Wave mode deactivated")
        }
    }
    
    private func onCameraStarted() {
        DispatchQueue.main.async { [weak self] in
            self?.menuBarController.setCameraRunning(true)
            self?.startTracking()
        }
    }
    
    private func onCameraStopped() {
        DispatchQueue.main.async { [weak self] in
            self?.menuBarController.setCameraRunning(false)
            self?.stopTracking()
        }
    }
    
    private func startCalibration() {
        guard cameraManager.isRunning else { return }
        
        gestureRecognizer.startCalibration()
        floatingOverlay.showGesture(.openPalm, confidence: 0.5, description: "Hold open palm for 2 seconds to calibrate")
    }
    
    private func onCalibrationProgress(progress: Double, samples: Int) {
        // Could show progress in floating overlay
        let percent = Int(progress * 100)
        floatingOverlay.showGesture(.openPalm, confidence: Float(progress), description: "Calibrating... \(percent)% (\(samples)/30 samples)")
    }
    
    private func onCalibrationComplete(success: Bool, handScale: Double) {
        DispatchQueue.main.async { [weak self] in
            self?.menuBarController.setCalibrated(success, handScale: handScale)
        }
        
        if success {
            floatingOverlay.showGesture(.openPalm, confidence: 1.0, description: "Calibration complete! Hand scale: \(String(format: "%.3f", handScale))")
            saveSettings()
        } else {
            floatingOverlay.showGesture(.openPalm, confidence: 0.3, description: "Calibration failed - not enough samples")
        }
    }
    
    private func toggleWaveMode() {
        gestureRecognizer.toggleWaveMode()
    }
    
    private func setSensitivity(_ value: Double) {
        gestureRecognizer.configuration.sensitivity = CGFloat(value)
        saveSettings()
    }
    
    private func applySettings() {
        gestureRecognizer.configuration.sensitivity = CGFloat(menuBarController.sensitivity)
        gestureRecognizer.configuration.handScale = CGFloat(menuBarController.handScale)
    }
    
    private func updateFPS() {
        frameCount += 1
        let now = Date()
        let elapsed = now.timeIntervalSince(lastFPSUpdate)
        
        if elapsed >= 0.5 {
            let fps = Int(Double(frameCount) / elapsed)
            frameCount = 0
            lastFPSUpdate = now
            
            DispatchQueue.main.async { [weak self] in
                self?.menuBarController.setFPS(fps)
            }
        }
    }
    
    private func gestureDescription(for gesture: GestureRecognizer.GestureType) -> String {
        switch gesture {
        case .openPalm: return "Move cursor with index finger"
        case .pinch: return "Click at cursor position"
        case .pinchDrag: return "Drag to scroll vertically"
        case .peace: return "Scroll up"
        case .fist: return "Pause tracking"
        case .thumbsUp: return "Press Enter"
        case .waveMode: return "Continuous cursor tracking"
        case .none: return "No gesture detected"
        }
    }
    
    private func handleError(_ error: Error, context: String) {
        print("[WAVE] \(context) Error: \(error)")
        
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "\(context) Error"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }
    
    private func onPermissionChanged(type: PermissionsManager.PermissionType, status: PermissionsManager.PermissionStatus) {
        print("[WAVE] Permission changed: \(type) = \(status)")
    }
    
    private func openSettings() {
        // Open settings window (could be a separate SwiftUI window)
        let alert = NSAlert()
        alert.messageText = "Settings"
        alert.informativeText = "Settings are managed through the menu bar. Use the sensitivity slider and toggles there."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    
    private func quit() {
        NSApp.terminate(nil)
    }
    
    // MARK: - Settings Persistence
    
    private func loadSettings() {
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let settings = try? JSONDecoder().decode(Settings.self, from: data) {
            menuBarController.setSensitivity(settings.sensitivity)
            menuBarController.setCalibrated(settings.calibrated, handScale: settings.handScale)
            menuBarController.setWaveModeActive(settings.waveModeActive)
        }
    }
    
    private func saveSettings() {
        let settings = Settings(
            sensitivity: menuBarController.sensitivity,
            calibrated: menuBarController.isCalibrated,
            handScale: menuBarController.handScale,
            waveModeActive: menuBarController.isWaveModeActive
        )
        
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: settingsKey)
        }
    }
}

// MARK: - Settings Model

private struct Settings: Codable {
    let sensitivity: Double
    let calibrated: Bool
    let handScale: Double
    let waveModeActive: Bool
}