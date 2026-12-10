import Foundation
import Vision
import CoreVideo
import CoreGraphics

/// Tracks hand poses using Vision framework's VNDetectHumanHandPoseRequest
final class HandTracker {
    
    // MARK: - Properties
    
    private let handPoseRequest: VNDetectHumanHandPoseRequest
    private let sequenceHandler = VNSequenceRequestHandler()
    private let processingQueue = DispatchQueue(label: "com.wave.handtracker", qos: .userInitiated)
    
    // Configuration
    var maximumHandCount: Int = 1
    var minimumDetectionConfidence: Float = 0.5
    
    // Callbacks
    var onHandDetected: (([HandObservation]) -> Void)?
    var onError: ((Error) -> Void)?
    
    // State
    private(set) var isProcessing = false
    
    // Landmark indices matching MediaPipe's 21 landmarks
    struct LandmarkIndex {
        static let wrist = 0
        // Thumb
        static let thumbCMC = 1
        static let thumbMCP = 2
        static let thumbIP = 3
        static let thumbTip = 4
        // Index
        static let indexMCP = 5
        static let indexPIP = 6
        static let indexDIP = 7
        static let indexTip = 8
        // Middle
        static let middleMCP = 9
        static let middlePIP = 10
        static let middleDIP = 11
        static let middleTip = 12
        // Ring
        static let ringMCP = 13
        static let ringPIP = 14
        static let ringDIP = 15
        static let ringTip = 16
        // Pinky
        static let pinkyMCP = 17
        static let pinkyPIP = 18
        static let pinkyDIP = 19
        static let pinkyTip = 20
    }
    
    // MediaPipe landmark names for reference
    static let landmarkNames = [
        "wrist",
        "thumb_cmc", "thumb_mcp", "thumb_ip", "thumb_tip",
        "index_mcp", "index_pip", "index_dip", "index_tip",
        "middle_mcp", "middle_pip", "middle_dip", "middle_tip",
        "ring_mcp", "ring_pip", "ring_dip", "ring_tip",
        "pinky_mcp", "pinky_pip", "pinky_dip", "pinky_tip"
    ]
    
    // MARK: - Initialization
    
    init() {
        handPoseRequest = VNDetectHumanHandPoseRequest()
        handPoseRequest.maximumHandCount = maximumHandCount
        handPoseRequest.revision = VNDetectHumanHandPoseRequestRevision1
    }
    
    // MARK: - Public Methods
    
    /// Process a video frame to detect hand poses
    func processFrame(_ pixelBuffer: CVPixelBuffer, timestamp: CMTime) {
        guard !isProcessing else { return }
        
        processingQueue.async { [weak self] in
            guard let self = self else { return }
            
            self.isProcessing = true
            defer { self.isProcessing = false }
            
            let requestHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .leftMirrored, options: [:])
            
            do {
                try requestHandler.perform([self.handPoseRequest])
                
                if let observations = self.handPoseRequest.results {
                    let handObservations = observations.compactMap { self.convertObservation($0) }
                    if !handObservations.isEmpty {
                        DispatchQueue.main.async {
                            self.onHandDetected?(handObservations)
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.onError?(error)
                }
            }
        }
    }
    
    /// Convert VNRecognizedPointsObservation to our HandObservation
    private func convertObservation(_ observation: VNHumanHandPoseObservation) -> HandObservation? {
        guard observation.confidence >= minimumDetectionConfidence else { return nil }
        
        var landmarks: [CGPoint] = Array(repeating: .zero, count: 21)
        var landmarkConfidences: [Float] = Array(repeating: 0, count: 21)
        
        // Get all recognized points
        let allPoints = try? observation.recognizedPoints(.all)
        
        guard let points = allPoints, !points.isEmpty else { return nil }
        
        var validLandmarkCount = 0
        
        // Map Vision JointNames to MediaPipe indices using string matching
        // VNRecognizedPointKey has a rawValue property that returns a String
        for (key, point) in points where point.confidence > 0.1 {
            let keyString = String(describing: key.rawValue)
            var targetIndex: Int?
            
            // Map by string matching using if-else
            if keyString == "wrist" {
                targetIndex = LandmarkIndex.wrist
            } else if keyString == "thumbCMC" {
                targetIndex = LandmarkIndex.thumbCMC
            } else if keyString == "thumbMCP" {
                targetIndex = LandmarkIndex.thumbMCP
            } else if keyString == "thumbIP" {
                targetIndex = LandmarkIndex.thumbIP
            } else if keyString == "thumbTip" {
                targetIndex = LandmarkIndex.thumbTip
            } else if keyString == "indexMCP" {
                targetIndex = LandmarkIndex.indexMCP
            } else if keyString == "indexPIP" {
                targetIndex = LandmarkIndex.indexPIP
            } else if keyString == "indexDIP" {
                targetIndex = LandmarkIndex.indexDIP
            } else if keyString == "indexTip" {
                targetIndex = LandmarkIndex.indexTip
            } else if keyString == "middleMCP" {
                targetIndex = LandmarkIndex.middleMCP
            } else if keyString == "middlePIP" {
                targetIndex = LandmarkIndex.middlePIP
            } else if keyString == "middleDIP" {
                targetIndex = LandmarkIndex.middleDIP
            } else if keyString == "middleTip" {
                targetIndex = LandmarkIndex.middleTip
            } else if keyString == "ringMCP" {
                targetIndex = LandmarkIndex.ringMCP
            } else if keyString == "ringPIP" {
                targetIndex = LandmarkIndex.ringPIP
            } else if keyString == "ringDIP" {
                targetIndex = LandmarkIndex.ringDIP
            } else if keyString == "ringTip" {
                targetIndex = LandmarkIndex.ringTip
            } else if keyString == "littleMCP" {
                targetIndex = LandmarkIndex.pinkyMCP
            } else if keyString == "littlePIP" {
                targetIndex = LandmarkIndex.pinkyPIP
            } else if keyString == "littleDIP" {
                targetIndex = LandmarkIndex.pinkyDIP
            } else if keyString == "littleTip" {
                targetIndex = LandmarkIndex.pinkyTip
            }
            
            if let idx = targetIndex {
                // Vision coordinates are normalized 0-1 with origin at bottom-left
                // Convert to top-left origin (like MediaPipe)
                landmarks[idx] = CGPoint(x: CGFloat(point.location.x), y: 1.0 - CGFloat(point.location.y))
                landmarkConfidences[idx] = point.confidence
                validLandmarkCount += 1
            }
        }
        
        // Require at least wrist + some fingertips for valid detection
        guard validLandmarkCount >= 5 else { return nil }
        
        // Calculate bounding box
        let validPoints = landmarks.enumerated().compactMap { index, point -> CGPoint? in
            landmarkConfidences[index] > 0.1 ? point : nil
        }
        
        let minX = validPoints.map { $0.x }.min() ?? 0
        let maxX = validPoints.map { $0.x }.max() ?? 0
        let minY = validPoints.map { $0.y }.min() ?? 0
        let maxY = validPoints.map { $0.y }.max() ?? 0
        
        let boundingBox = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        
        return HandObservation(
            landmarks: landmarks,
            landmarkConfidences: landmarkConfidences,
            boundingBox: boundingBox,
            confidence: observation.confidence,
            chirality: observation.chirality == .left ? .left : .right
        )
    }
    
    // MARK: - Configuration
    
    func updateConfiguration(maxHands: Int, minConfidence: Float) {
        maximumHandCount = maxHands
        minimumDetectionConfidence = minConfidence
        handPoseRequest.maximumHandCount = maxHands
    }
}

/// Represents a detected hand with 21 landmarks
struct HandObservation {
    let landmarks: [CGPoint]           // 21 landmarks in MediaPipe order
    let landmarkConfidences: [Float]   // Confidence for each landmark
    let boundingBox: CGRect            // Normalized bounding box
    let confidence: Float              // Overall detection confidence
    let chirality: HandChirality       // Left or right hand
    
    enum HandChirality {
        case left, right
    }
    
    /// Get landmark by MediaPipe index
    subscript(index: Int) -> CGPoint {
        guard index >= 0 && index < landmarks.count else { return .zero }
        return landmarks[index]
    }
    
    /// Get landmark confidence by MediaPipe index
    func confidence(for index: Int) -> Float {
        guard index >= 0 && index < landmarkConfidences.count else { return 0 }
        return landmarkConfidences[index]
    }
    
    /// Check if a landmark is reliably detected
    func isLandmarkReliable(_ index: Int, threshold: Float = 0.3) -> Bool {
        confidence(for: index) >= threshold
    }
    
    /// Distance between two landmarks (normalized 0-1)
    func distance(from: Int, to: Int) -> CGFloat {
        let p1 = self[from]
        let p2 = self[to]
        return hypot(p1.x - p2.x, p1.y - p2.y)
    }
    
    /// Distance between two landmarks in 3D (using Z from confidence as proxy)
    func distance3D(from: Int, to: Int) -> CGFloat {
        let p1 = self[from]
        let p2 = self[to]
        let z1 = CGFloat(confidence(for: from))
        let z2 = CGFloat(confidence(for: to))
        return sqrt((p1.x - p2.x)*(p1.x - p2.x) + (p1.y - p2.y)*(p1.y - p2.y) + (z1 - z2)*(z1 - z2))
    }
}

/// Finger extension states
struct FingerStates {
    let thumb: Bool
    let index: Bool
    let middle: Bool
    let ring: Bool
    let pinky: Bool
    
    var extendedCount: Int {
        [thumb, index, middle, ring, pinky].filter { $0 }.count
    }
    
    var isOpenPalm: Bool {
        extendedCount >= 4
    }
    
    var isFist: Bool {
        extendedCount == 0
    }
    
    var isPeace: Bool {
        extendedCount == 2 && index && middle && !ring && !pinky && !thumb
    }
    
    var isThumbsUp: Bool {
        extendedCount == 1 && thumb
    }
    
    var isPinch: Bool {
        // Only thumb and index tips close, others not extended
        !thumb && !index && !middle && !ring && !pinky
    }
}