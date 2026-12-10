import Foundation
import AVFoundation
import CoreVideo
import CoreGraphics

/// Manages the AVCaptureSession for webcam input
final class CameraManager: NSObject {
    
    // MARK: - Properties
    
    private let captureSession = AVCaptureSession()
    private var videoDeviceInput: AVCaptureDeviceInput?
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "com.wave.camera.session", qos: .userInitiated)
    private let videoOutputQueue = DispatchQueue(label: "com.wave.camera.videoOutput", qos: .userInitiated)
    
    var onFrameCaptured: ((CVPixelBuffer, CMTime) -> Void)?
    var onSessionStarted: (() -> Void)?
    var onSessionStopped: (() -> Void)?
    var onError: ((Error) -> Void)?
    
    private(set) var isRunning = false
    private(set) var currentDevice: AVCaptureDevice?
    
    // Camera configuration
    private let preferredWidth: Int = 1280
    private let preferredHeight: Int = 720
    private let preferredFPS: Int = 30
    
    // MARK: - Initialization
    
    override init() {
        super.init()
        setupCaptureSession()
    }
    
    // MARK: - Public Methods
    
    /// Starts the camera session
    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            if self.captureSession.isRunning {
                return
            }
            
            self.captureSession.startRunning()
            
            DispatchQueue.main.async {
                self.isRunning = true
                self.onSessionStarted?()
            }
        }
    }
    
    /// Stops the camera session
    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            if !self.captureSession.isRunning {
                return
            }
            
            self.captureSession.stopRunning()
            
            DispatchQueue.main.async {
                self.isRunning = false
                self.onSessionStopped?()
            }
        }
    }
    
    /// Switches to a different camera device
    func switchCamera(to device: AVCaptureDevice) {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            self.captureSession.beginConfiguration()
            
            // Remove existing input
            if let existingInput = self.videoDeviceInput {
                self.captureSession.removeInput(existingInput)
            }
            
            do {
                let newInput = try AVCaptureDeviceInput(device: device)
                if self.captureSession.canAddInput(newInput) {
                    self.captureSession.addInput(newInput)
                    self.videoDeviceInput = newInput
                    self.currentDevice = device
                } else {
                    // Restore previous input
                    if let existingInput = self.videoDeviceInput {
                        self.captureSession.addInput(existingInput)
                    }
                    throw CameraError.cannotAddInput
                }
            } catch {
                self.onError?(error)
            }
            
            self.captureSession.commitConfiguration()
        }
    }
    
    /// Returns available camera devices
    func availableDevices() -> [AVCaptureDevice] {
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .externalUnknown],
            mediaType: .video,
            position: .unspecified
        )
        return discoverySession.devices
    }
    
    // MARK: - Private Methods
    
    private func setupCaptureSession() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .high
        
        // Setup video input
        guard let defaultDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            captureSession.commitConfiguration()
            return
        }
        
        currentDevice = defaultDevice
        
        do {
            videoDeviceInput = try AVCaptureDeviceInput(device: defaultDevice)
            if captureSession.canAddInput(videoDeviceInput!) {
                captureSession.addInput(videoDeviceInput!)
            }
        } catch {
            onError?(error)
            captureSession.commitConfiguration()
            return
        }
        
        // Configure device for optimal performance
        configureDevice(defaultDevice)
        
        // Setup video output
        videoDataOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoDataOutput.alwaysDiscardsLateVideoFrames = true
        videoDataOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
        
        if captureSession.canAddOutput(videoDataOutput) {
            captureSession.addOutput(videoDataOutput)
            
            // Set video orientation
            if let connection = videoDataOutput.connection(with: .video) {
                connection.videoRotationAngle = 0
            }
        }
        
        captureSession.commitConfiguration()
    }
    
    private func configureDevice(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            
            // Set preferred frame rate
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(preferredFPS))
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(preferredFPS))
            
            // Set preferred resolution
            let formats = device.formats.filter { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                return dimensions.width >= preferredWidth && dimensions.height >= preferredHeight
            }
            
            if let bestFormat = formats.max(by: { format1, format2 in
                let dim1 = CMVideoFormatDescriptionGetDimensions(format1.formatDescription)
                let dim2 = CMVideoFormatDescriptionGetDimensions(format2.formatDescription)
                return (dim1.width * dim1.height) < (dim2.width * dim2.height)
            }) {
                device.activeFormat = bestFormat
            }
            
            // Enable auto exposure and focus for better tracking
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            
            device.unlockForConfiguration()
        } catch {
            onError?(error)
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        
        onFrameCaptured?(pixelBuffer, presentationTime)
    }
    
    func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // Frame dropped - could log for debugging
    }
}

// MARK: - Errors

enum CameraError: LocalizedError {
    case noDeviceAvailable
    case cannotAddInput
    case cannotAddOutput
    case sessionNotRunning
    
    var errorDescription: String? {
        switch self {
        case .noDeviceAvailable:
            return "No camera device available"
        case .cannotAddInput:
            return "Cannot add camera input to session"
        case .cannotAddOutput:
            return "Cannot add video output to session"
        case .sessionNotRunning:
            return "Camera session is not running"
        }
    }
}