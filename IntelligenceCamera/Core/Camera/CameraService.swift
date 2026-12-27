import AVFoundation
import Foundation
import os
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

    private let logger = Logger(subsystem: "com.intelligencecamera.app", category: "CameraService")
    private let sessionQueue = DispatchQueue(label: "com.intelligencecamera.session", qos: .userInitiated)
    private let videoOutputQueue = DispatchQueue(label: "com.intelligencecamera.videoOutput", qos: .utility)

    private var videoDeviceInput: AVCaptureDeviceInput?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()

    private let frameExtractor = FrameExtractor()
    private let stateLock = NSLock()

    private var currentPosition: AVCaptureDevice.Position = .back
    private var isConfigured = false
    private var loggedFirstFrame = false
    private var lastSampleTimestamp: TimeInterval = 0
    private var latestExtractedFrame: ExtractedFrame?
    private var targetMaxDimension: Int = 512
    private var targetJPEGQuality: Double = 0.65

    private var photoCaptureContinuation: CheckedContinuation<UIImage, Error>?
    private var notificationObservers: [NSObjectProtocol] = []

    override init() {
        super.init()
        setupSessionNotifications()
    }

    deinit {
        for observer in notificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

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
                print("[CameraService] startRunning finished: isRunning=\(self.session.isRunning), inputs=\(self.session.inputs.count), outputs=\(self.session.outputs.count)")
                self.logger.info("AVCaptureSession started. isRunning=\(self.session.isRunning)")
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

    /// Maps user-facing zoom factor (e.g. 0.5x, 1.0x, 2.0x, 3.0x) to the physical/virtual device zoom factor.
    func setZoom(factor displayFactor: Double) {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDeviceInput?.device else { return }
            let wideBase = self.wideLensBaseZoomFactor(for: device)
            let deviceZoom = displayFactor * wideBase
            do {
                try device.lockForConfiguration()
                let minZoom = Double(device.minAvailableVideoZoomFactor)
                let maxZoom = min(Double(device.maxAvailableVideoZoomFactor), wideBase * 6.0)
                let clamped = min(max(deviceZoom, minZoom), maxZoom)
                device.ramp(toVideoZoomFactor: CGFloat(clamped), withRate: 8.0)
                device.unlockForConfiguration()
            } catch {
                self.logger.error("Failed to set zoom: \(error.localizedDescription)")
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
                guard self.session.isRunning else {
                    continuation.resume(throwing: NSError(
                        domain: "CameraService",
                        code: -3,
                        userInfo: [NSLocalizedDescriptionKey: "相机会话未运行，请稍后重试。"]
                    ))
                    return
                }

                self.photoCaptureContinuation = continuation

                if let connection = self.photoOutput.connection(with: .video),
                   connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }

                let settings: AVCapturePhotoSettings
                if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                } else {
                    settings = AVCapturePhotoSettings()
                }
                if self.photoOutput.supportedFlashModes.contains(.off) {
                    settings.flashMode = .off
                }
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

    private func wideLensBaseZoomFactor(for device: AVCaptureDevice) -> Double {
        // On virtual multi-camera devices with an ultra-wide lens (Triple / DualWide),
        // zoomFactor 1.0 is 0.5x Ultra-Wide, and the first switch-over factor (typically 2.0) is 1.0x Main Wide.
        if device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera,
           let firstSwitch = device.virtualDeviceSwitchOverVideoZoomFactors.first {
            return firstSwitch.doubleValue
        }
        return 1.0
    }

    private func setupSessionNotifications() {
        let runtimeErr = NotificationCenter.default.addObserver(
            forName: .AVCaptureSessionRuntimeError,
            object: session,
            queue: nil
        ) { [weak self] note in
            guard let self else { return }
            let err = note.userInfo?[AVCaptureSessionErrorKey] as? NSError
            print("[CameraService] RUNTIME ERROR: \(err?.localizedDescription ?? "unknown") code=\(err?.code ?? -1)")
            self.logger.error("AVCaptureSession runtime error: \(err?.localizedDescription ?? "unknown")")
            self.sessionQueue.async {
                if !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }
        let interrupted = NotificationCenter.default.addObserver(
            forName: .AVCaptureSessionWasInterrupted,
            object: session,
            queue: nil
        ) { [weak self] note in
            print("[CameraService] INTERRUPTED: \(String(describing: note.userInfo))")
            self?.logger.warning("AVCaptureSession interrupted: \(String(describing: note.userInfo))")
        }
        let interruptionEnded = NotificationCenter.default.addObserver(
            forName: .AVCaptureSessionInterruptionEnded,
            object: session,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            print("[CameraService] INTERRUPTION ENDED, restarting session if needed")
            self.sessionQueue.async {
                if !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }
        notificationObservers = [runtimeErr, interrupted, interruptionEnded]
    }

    private func configureSession(position: AVCaptureDevice.Position) {
        session.beginConfiguration()

        if session.canSetSessionPreset(.photo) {
            session.sessionPreset = .photo
        }

        if let existingInput = videoDeviceInput {
            session.removeInput(existingInput)
        }

        guard let device = selectBestCamera(for: position) else {
            logger.error("No camera device available for position \(position.rawValue)")
            session.commitConfiguration()
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                logger.error("Cannot add AVCaptureDeviceInput for \(device.localizedName)")
                session.commitConfiguration()
                return
            }
            session.addInput(input)
            videoDeviceInput = input
            print("[CameraService] Configured device: \(device.localizedName) type=\(device.deviceType.rawValue)")
            logger.info("Configured camera device: \(device.localizedName) (\(device.deviceType.rawValue))")
        } catch {
            print("[CameraService] ERROR creating input: \(error.localizedDescription)")
            logger.error("Failed creating AVCaptureDeviceInput: \(error.localizedDescription)")
            session.commitConfiguration()
            return
        }

        stateLock.lock()
        currentPosition = position
        stateLock.unlock()

        if !isConfigured {
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                photoOutput.maxPhotoQualityPrioritization = .balanced
            }

            // Do NOT force 32BGRA on multi-camera .photo sessions; let AVFoundation use its
            // native hardware YUV pixel format (handled natively by CIImage) to prevent green/black frames.
            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            videoDataOutput.videoSettings = nil
            videoDataOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
            if session.canAddOutput(videoDataOutput) {
                session.addOutput(videoDataOutput)
            }
            isConfigured = true
        }

        session.commitConfiguration()

        // Set default 1.0x main wide lens AFTER commitConfiguration() so activeFormat is finalized.
        let defaultZoom = wideLensBaseZoomFactor(for: device)
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = CGFloat(min(max(defaultZoom, Double(device.minAvailableVideoZoomFactor)), Double(device.maxAvailableVideoZoomFactor)))
            device.unlockForConfiguration()
        } catch {
            logger.error("Failed setting initial zoom: \(error.localizedDescription)")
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
        if !loggedFirstFrame {
            loggedFirstFrame = true
            let fmt = CMSampleBufferGetFormatDescription(sampleBuffer)
            let dims = fmt.map { CMVideoFormatDescriptionGetDimensions($0) }
            print("[CameraService] FIRST FRAME RECEIVED! dims=\(dims?.width ?? 0)x\(dims?.height ?? 0)")
        }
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
