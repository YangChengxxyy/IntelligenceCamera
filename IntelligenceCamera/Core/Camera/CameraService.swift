import AVFoundation
import Foundation
import Photos
import UIKit

enum CameraAuthorizationState: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case unavailable
}

final class CameraService: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.intelligencecamera.session", qos: .userInitiated)
    private let videoOutputQueue = DispatchQueue(label: "com.intelligencecamera.videoOutput", qos: .utility)

    private var videoDeviceInput: AVCaptureDeviceInput?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()

    private let frameExtractor = FrameExtractor()
    private let stateLock = NSLock()

    private var currentPosition: AVCaptureDevice.Position = .back
    private var isConfigured = false
    private var lastSampleTimestamp: TimeInterval = 0
    private var latestExtractedFrame: ExtractedFrame?
    private var targetMaxDimension: Int = 512
    private var targetJPEGQuality: Double = 0.65

    private var photoCaptureContinuation: CheckedContinuation<UIImage, Error>?

    var isFrontCamera: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return currentPosition == .front
    }

    func updateExtractionOptions(maxDimension: Int, jpegQuality: Double) {
        stateLock.lock()
        targetMaxDimension = maxDimension
        targetJPEGQuality = jpegQuality
        stateLock.unlock()
    }

    func latestFrame() -> ExtractedFrame? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return latestExtractedFrame
    }

    func checkAuthorization() async -> CameraAuthorizationState {
        #if targetEnvironment(simulator)
        return .unavailable
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .authorized
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .authorized : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
        #endif
    }

    func startSession() {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession(position: self.currentPosition)
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
        #endif
    }

    func stopSession() {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
        #endif
    }

    func switchCamera() async -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: false)
                    return
                }
                let nextPosition: AVCaptureDevice.Position = (self.currentPosition == .back) ? .front : .back
                self.configureSession(position: nextPosition)
                continuation.resume(returning: self.currentPosition == .front)
            }
        }
        #endif
    }

    func setZoom(factor: Double) {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let device = self?.videoDeviceInput?.device else { return }
            do {
                try device.lockForConfiguration()
                let minZoom = Double(device.minAvailableVideoZoomFactor)
                let maxZoom = min(Double(device.maxAvailableVideoZoomFactor), 6.0)
                let clamped = min(max(factor, minZoom), maxZoom)
                device.ramp(toVideoZoomFactor: CGFloat(clamped), withRate: 8.0)
                device.unlockForConfiguration()
            } catch {
                // Ignore transient lock failures
            }
        }
        #endif
    }

    func setExposureBias(_ bias: Double) {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let device = self?.videoDeviceInput?.device else { return }
            do {
                try device.lockForConfiguration()
                let clamped = Float(min(max(bias, Double(device.minExposureTargetBias)), Double(device.maxExposureTargetBias)))
                device.setExposureTargetBias(clamped)
                device.unlockForConfiguration()
            } catch {
                // Ignore transient lock failures
            }
        }
        #endif
    }

    func focusAndExpose(at devicePoint: CGPoint) {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let device = self?.videoDeviceInput?.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {
                // Ignore transient lock failures
            }
        }
        #endif
    }

    func capturePhoto() async throws -> UIImage {
        #if targetEnvironment(simulator)
        return Self.makeSimulatorMockPhoto()
        #else
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: NSError(domain: "CameraService", code: -1))
                    return
                }
                self.photoCaptureContinuation = continuation
                let settings = AVCapturePhotoSettings()
                settings.flashMode = .off
                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
        #endif
    }

    func saveToPhotoLibrary(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw NSError(
                domain: "PhotoLibrary",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "未获得相册写入权限，请在系统设置中开启。"]
            )
        }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }

    static func makeSimulatorMockPhoto() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 720, height: 960))
        return renderer.image { ctx in
            UIColor.systemIndigo.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 720, height: 960))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 36),
                .foregroundColor: UIColor.white
            ]
            let text = "Simulator Preview\nIntelligenceCamera"
            text.draw(in: CGRect(x: 80, y: 400, width: 560, height: 180), withAttributes: attrs)
        }
    }

    private func configureSession(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .photo

        if let existingInput = videoDeviceInput {
            session.removeInput(existingInput)
        }

        guard let device = selectBestCamera(for: position),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }

        session.addInput(input)
        videoDeviceInput = input

        stateLock.lock()
        currentPosition = position
        stateLock.unlock()

        if !isConfigured {
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
            }

            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            videoDataOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            videoDataOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
            if session.canAddOutput(videoDataOutput) {
                session.addOutput(videoDataOutput)
            }
            isConfigured = true
        }
    }

    private func selectBestCamera(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .back {
            let discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
                mediaType: .video,
                position: .back
            )
            return discovery.devices.first
        } else {
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
    }
}

extension CameraService: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let continuation = photoCaptureContinuation
        photoCaptureContinuation = nil

        if let error {
            continuation?.resume(throwing: error)
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            continuation?.resume(throwing: NSError(domain: "CameraService", code: -2, userInfo: [NSLocalizedDescriptionKey: "照片数据生成失败"]))
            return
        }

        continuation?.resume(returning: image)
    }
}

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Throttle extraction to ~1.5 FPS so preview stays smooth and CPU/memory stay low.
        let now = CACurrentMediaTime()
        guard now - lastSampleTimestamp >= 0.65 else { return }
        lastSampleTimestamp = now

        stateLock.lock()
        let maxDim = targetMaxDimension
        let quality = targetJPEGQuality
        let isFront = (currentPosition == .front)
        stateLock.unlock()

        if let extracted = frameExtractor.extractJPEG(
            from: sampleBuffer,
            maxDimension: maxDim,
            jpegQuality: quality,
            isFrontCamera: isFront
        ) {
            stateLock.lock()
            latestExtractedFrame = extracted
            stateLock.unlock()
        }
    }
}
