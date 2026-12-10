import Foundation
import CoreGraphics

/// Recognizes gestures from hand landmarks
final class GestureRecognizer {
    
    // MARK: - Types
    
    enum GestureType: String, CaseIterable {
        case openPalm = "open_palm"
        case pinch = "pinch"
        case pinchDrag = "pinch_drag"
        case peace = "peace"
        case fist = "fist"
        case thumbsUp = "thumbs_up"
        case waveMode = "wave_mode"
        case none = "none"
        
        var displayName: String {
            switch self {
            case .openPalm: return "Open Palm"
            case .pinch: return "Pinch"
            case .pinchDrag: return "Pinch + Drag"
            case .peace: return "Peace Sign"
            case .fist: return "Fist"
            case .thumbsUp: return "Thumbs Up"
            case .waveMode: return "Wave Mode"
            case .none: return "None"
            }
        }
        
        var systemImage: String {
            switch self {
            case .openPalm: return "hand.raised.fill"
            case .pinch: return "pinch"
            case .pinchDrag: return "hand.draw"
            case .peace: return "peacesign"
            case .fist: return "hand.fist.fill"
            case .thumbsUp: return "hand.thumbsup.fill"
            case .waveMode: return "waveform"
            case .none: return "hand.raised.slash"
            }
        }
        
        var action: GestureAction {
            switch self {
            case .openPalm: return .move
            case .pinch: return .click
            case .pinchDrag: return .drag
            case .peace: return .scrollUp
            case .fist: return .pause
            case .thumbsUp: return .enter
            case .waveMode: return .toggleWaveMode
            case .none: return .none
            }
        }
    }
    
    enum GestureAction {
        case move
        case click
        case drag
        case scrollUp
        case pause
        case enter
        case toggleWaveMode
        case none
    }
    
    struct RecognizedGesture {
        let type: GestureType
        let confidence: Float
        let handObservation: HandObservation
        let timestamp: TimeInterval
    }
    
    // MARK: - Configuration
    
    struct Configuration {
        // Distance thresholds (normalized 0-1)
        var pinchThreshold: CGFloat = 0.05
        var fingerExtendedThreshold: CGFloat = 0.5
        var thumbExtendedThreshold: CGFloat = 0.3
        
        // Smoothing
        var smoothingFactor: CGFloat = 0.3
        var debounceMs: Int = 300
        var holdDurationMs: Int = 1500
        
        // Calibration
        var calibrationDurationMs: Int = 2000
        var calibrationSamples: Int = 30
        
        // Hand scale multiplier (from calibration)
        var handScale: CGFloat = 1.0
        
        // Sensitivity (0-1, higher = more sensitive)
        var sensitivity: CGFloat = 0.5
    }
    
    // MARK: - Properties
    
    var configuration = Configuration()
    
    // Callbacks
    var onGestureRecognized: ((RecognizedGesture) -> Void)?
    var onGestureChanged: ((GestureType, GestureType) -> Void)?
    var onWaveModeToggle: (() -> Void)?
    
    // State
    private var currentGesture: GestureType = .none
    private var previousGesture: GestureType = .none
    private var gestureStartTime: TimeInterval = 0
    private var gestureHoldStartTime: TimeInterval = 0
    private var lastGestureChangeTime: TimeInterval = 0
    private var debouncedGesture: GestureType = .none
    private var waveModeActive: Bool = false
    private var waveModeTriggered: Bool = false
    private var isDragging: Bool = false
    
    // Calibration
    private var isCalibrating: Bool = false
    private var calibrationStartTime: TimeInterval = 0
    private var calibrationSamples: [CGFloat] = []
    var onCalibrationProgress: ((Double, Int) -> Void)?
    var onCalibrationComplete: ((Bool, CGFloat) -> Void)?
    
    // Finger state tracking
    private let fingerIndices = [
        "thumb": [1, 2, 3, 4],
        "index": [5, 6, 7, 8],
        "middle": [9, 10, 11, 12],
        "ring": [13, 14, 15, 16],
        "pinky": [17, 18, 19, 20]
    ]
    
    // MARK: - Public Methods
    
    /// Process hand observation and detect gestures
    func processHand(_ observation: HandObservation, timestamp: TimeInterval) {
        // Handle calibration mode
        if isCalibrating {
            processCalibration(observation, timestamp: timestamp)
            return
        }
        
        // Detect gesture
        let detectedGesture = detectGesture(observation)
        updateGestureState(detectedGesture, observation: observation, timestamp: timestamp)
    }
    
    /// Start hand calibration
    func startCalibration() {
        isCalibrating = true
        calibrationSamples = []
        calibrationStartTime = Date().timeIntervalSince1970
    }
    
    /// Toggle wave mode
    func toggleWaveMode() {
        waveModeActive.toggle()
        onWaveModeToggle?()
    }
    
    var isWaveModeActive: Bool {
        waveModeActive
    }
    
    var currentGestureType: GestureType {
        currentGesture
    }
    
    // MARK: - Private Methods - Gesture Detection
    
    private func detectGesture(_ observation: HandObservation) -> (GestureType, Float)? {
        let fingerStates = getFingerStates(observation)
        let pinchDistance = observation.distance(from: 4, to: 8) // thumb_tip to index_tip
        
        // Scale threshold by calibrated hand size and sensitivity
        let scaledPinchThreshold = configuration.pinchThreshold * configuration.handScale * (1 + (0.5 - configuration.sensitivity))
        
        // FIST - No fingers extended
        if fingerStates.isFist {
            return (.fist, 0.95)
        }
        
        // THUMBS_UP - Only thumb extended, pointing up
        if fingerStates.isThumbsUp {
            let thumbTip = observation[4]
            let wrist = observation[0]
            // Thumb tip should be above wrist (smaller Y = higher up)
            if thumbTip.y < wrist.y - 0.05 {
                return (.thumbsUp, 0.9)
            }
        }
        
        // PEACE - Index and middle extended, others curled
        if fingerStates.isPeace {
            return (.peace, 0.9)
        }
        
        // PINCH - Thumb + Index tips close, others curled
        if pinchDistance < scaledPinchThreshold {
            let otherExtended = fingerStates.middle || fingerStates.ring || fingerStates.pinky
            if !otherExtended {
                let isDrag = isDragging || (currentGesture == .pinch)
                return (isDrag ? .pinchDrag : .pinch, 0.95)
            }
        }
        
        // OPEN_PALM - All fingers extended (or at least 4)
        if fingerStates.isOpenPalm {
            return (.openPalm, 0.85)
        }
        
        return nil
    }
    
    private func getFingerStates(_ observation: HandObservation) -> FingerStates {
        let landmarks = observation.landmarks
        
        // Thumb: check if tip is further from wrist than MCP (horizontal extension)
        let wrist = landmarks[0]
        let thumbTip = landmarks[4]
        let thumbMCP = landmarks[2]
        let thumbExtended = abs(thumbTip.x - wrist.x) > abs(thumbMCP.x - wrist.x) * (1 + configuration.thumbExtendedThreshold)
        
        // Other fingers: tip above PIP (Y smaller = extended in top-left origin)
        let indexExtended = isFingerExtended(landmarks, tip: 8, pip: 6, mcp: 5)
        let middleExtended = isFingerExtended(landmarks, tip: 12, pip: 10, mcp: 9)
        let ringExtended = isFingerExtended(landmarks, tip: 16, pip: 14, mcp: 13)
        let pinkyExtended = isFingerExtended(landmarks, tip: 20, pip: 18, mcp: 17)
        
        return FingerStates(
            thumb: thumbExtended,
            index: indexExtended,
            middle: middleExtended,
            ring: ringExtended,
            pinky: pinkyExtended
        )
    }
    
    private func isFingerExtended(_ landmarks: [CGPoint], tip: Int, pip: Int, mcp: Int) -> Bool {
        let tipPoint = landmarks[tip]
        let pipPoint = landmarks[pip]
        let mcpPoint = landmarks[mcp]
        
        // Finger extended if tip is significantly above PIP
        // Using relative distance from MCP to PIP as baseline
        let fingerLength = pipPoint.y - mcpPoint.y
        let extensionAmount = pipPoint.y - tipPoint.y
        
        return extensionAmount > configuration.fingerExtendedThreshold * fingerLength
    }
    
    private func updateGestureState(_ detectedGesture: (GestureType, Float)?, observation: HandObservation, timestamp: TimeInterval) {
        let now = timestamp
        
        if let (gesture, confidence) = detectedGesture {
            // New gesture detected
            if currentGesture != gesture {
                previousGesture = currentGesture
                currentGesture = gesture
                gestureStartTime = now
                gestureHoldStartTime = now
                waveModeTriggered = false
            }
            
            // Check for hold (WAVE MODE toggle) - only for open palm
            if gesture == .openPalm && now - gestureHoldStartTime >= Double(configuration.holdDurationMs) / 1000.0 {
                if !waveModeTriggered {
                    waveModeTriggered = true
                    toggleWaveMode()
                }
            } else if gesture != .openPalm {
                waveModeTriggered = false
                gestureHoldStartTime = now
            }
            
            // Debounce: only commit after debounceMs
            let debounceInterval = Double(configuration.debounceMs) / 1000.0
            if now - lastGestureChangeTime >= debounceInterval {
                if debouncedGesture != gesture {
                    debouncedGesture = gesture
                    lastGestureChangeTime = now
                    onGestureChanged?(previousGesture, gesture)
                    
                    let recognized = RecognizedGesture(
                        type: gesture,
                        confidence: confidence,
                        handObservation: observation,
                        timestamp: now
                    )
                    onGestureRecognized?(recognized)
                }
            }
        } else {
            // No gesture detected
            if currentGesture != .none {
                previousGesture = currentGesture
                currentGesture = .none
                gestureStartTime = 0
                waveModeTriggered = false
            }
            debouncedGesture = .none
        }
        
        // Handle drag state
        if currentGesture == .pinchDrag {
            if !isDragging {
                isDragging = true
            }
        } else if isDragging {
            isDragging = false
        }
    }
    
    // MARK: - Calibration
    
    private func processCalibration(_ observation: HandObservation, timestamp: TimeInterval) {
        let now = timestamp
        let elapsed = now - calibrationStartTime
        
        // Check if hand is open palm
        let fingerStates = getFingerStates(observation)
        
        if fingerStates.isOpenPalm {
            // Valid sample - calculate hand scale (distance from wrist to middle fingertip)
            let wrist = observation[0]
            let middleTip = observation[12]
            let handSize = hypot(wrist.x - middleTip.x, wrist.y - middleTip.y)
            calibrationSamples.append(handSize)
        }
        
        // Update progress
        let durationSec = Double(configuration.calibrationDurationMs) / 1000.0
        let progress = min(1.0, elapsed / durationSec)
        onCalibrationProgress?(progress, calibrationSamples.count)
        
        // Check if calibration complete
        if elapsed >= durationSec {
            finishCalibration()
        }
    }
    
    private func finishCalibration() {
        isCalibrating = false
        
        let success = calibrationSamples.count >= 5
        var handScale: CGFloat = 1.0
        
        if success {
            let sum = calibrationSamples.reduce(0, +)
            handScale = sum / CGFloat(calibrationSamples.count)
            configuration.handScale = handScale
        }
        
        onCalibrationComplete?(success, handScale)
    }
}