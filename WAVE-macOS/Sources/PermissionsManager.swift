import Foundation
import AVFoundation
import ApplicationServices
import AppKit

/// Manages camera and accessibility permissions
final class PermissionsManager {
    
    // MARK: - Types
    
    enum PermissionType {
        case camera
        case accessibility
    }
    
    enum PermissionStatus {
        case notDetermined
        case granted
        case denied
        case restricted
    }
    
    // MARK: - Properties
    
    static let shared = PermissionsManager()
    
    var onPermissionChanged: ((PermissionType, PermissionStatus) -> Void)?
    
    // MARK: - Initialization
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Check camera permission status
    func cameraPermissionStatus() -> PermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: return .notDetermined
        case .authorized: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .denied
        }
    }
    
    /// Check accessibility permission status
    func accessibilityPermissionStatus() -> PermissionStatus {
        let trusted = AXIsProcessTrusted()
        return trusted ? .granted : .denied
    }
    
    /// Request camera permission
    func requestCameraPermission(completion: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                let status: PermissionStatus = granted ? .granted : .denied
                self?.onPermissionChanged?(.camera, status)
                completion(granted)
            }
        }
    }
    
    /// Request accessibility permission (shows system prompt)
    func requestAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let result = AXIsProcessTrustedWithOptions(options as CFDictionary)
        
        let status: PermissionStatus = result ? .granted : .denied
        onPermissionChanged?(.accessibility, status)
        
        return result
    }
    
    /// Check if all required permissions are granted
    func hasAllPermissions() -> Bool {
        return cameraPermissionStatus() == .granted && accessibilityPermissionStatus() == .granted
    }
    
    /// Get missing permissions
    func missingPermissions() -> [PermissionType] {
        var missing: [PermissionType] = []
        
        if cameraPermissionStatus() != .granted {
            missing.append(.camera)
        }
        if accessibilityPermissionStatus() != .granted {
            missing.append(.accessibility)
        }
        
        return missing
    }
    
    /// Open System Settings to the appropriate privacy pane
    func openSystemSettings(for permission: PermissionType) {
        let urlString: String
        
        switch permission {
        case .camera:
            urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
        case .accessibility:
            urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        }
        
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
    
    /// Show permission instructions in an alert
    func showPermissionInstructions(for permission: PermissionType, onOpenSettings: @escaping () -> Void) {
        let alert = NSAlert()
        
        switch permission {
        case .camera:
            alert.messageText = "Camera Permission Required"
            alert.informativeText = "WAVE needs camera access to track your hand gestures. Please grant permission in System Settings > Privacy & Security > Camera."
        case .accessibility:
            alert.messageText = "Accessibility Permission Required"
            alert.informativeText = "WAVE needs accessibility access to control the mouse cursor and simulate clicks. Please grant permission in System Settings > Privacy & Security > Accessibility."
        }
        
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            onOpenSettings()
        }
    }
    
    /// Show combined permission onboarding
    func showOnboardingIfNeeded(onComplete: @escaping () -> Void) {
        let missing = missingPermissions()
        
        guard !missing.isEmpty else {
            onComplete()
            return
        }
        
        let alert = NSAlert()
        alert.messageText = "Welcome to WAVE"
        alert.informativeText = "WAVE requires the following permissions to function:\n\n" +
            missing.map { permission in
                switch permission {
                case .camera: return "📷 Camera — for hand tracking"
                case .accessibility: return "♿ Accessibility — for mouse control"
                }
            }.joined(separator: "\n") +
            "\n\nPlease grant these permissions to continue."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Grant Permissions")
        alert.addButton(withTitle: "Quit")
        
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            // Request permissions sequentially
            requestPermissionsSequentially(missing, index: 0) { [weak self] in
                DispatchQueue.main.async {
                    onComplete()
                }
            }
        } else {
            NSApp.terminate(nil)
        }
    }
    
    private func requestPermissionsSequentially(_ permissions: [PermissionType], index: Int, completion: @escaping () -> Void) {
        guard index < permissions.count else {
            completion()
            return
        }
        
        let permission = permissions[index]
        
        switch permission {
        case .camera:
            requestCameraPermission { [weak self] _ in
                self?.requestPermissionsSequentially(permissions, index: index + 1, completion: completion)
            }
        case .accessibility:
            _ = requestAccessibilityPermission()
            // Accessibility permission is asynchronous (user must approve in settings)
            // Poll for a few seconds
            pollAccessibilityPermission { [weak self] granted in
                self?.requestPermissionsSequentially(permissions, index: index + 1, completion: completion)
            }
        }
    }
    
    private func pollAccessibilityPermission(maxAttempts: Int = 20, interval: TimeInterval = 0.5, attempt: Int = 0, completion: @escaping (Bool) -> Void) {
        guard attempt < maxAttempts else {
            completion(false)
            return
        }
        
        let trusted = AXIsProcessTrusted()
        if trusted {
            onPermissionChanged?(.accessibility, .granted)
            completion(true)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
                self?.pollAccessibilityPermission(maxAttempts: maxAttempts, interval: interval, attempt: attempt + 1, completion: completion)
            }
        }
    }
}