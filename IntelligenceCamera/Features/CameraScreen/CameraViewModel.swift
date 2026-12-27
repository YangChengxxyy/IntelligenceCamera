import Foundation
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class CameraViewModel {
    let cameraService = CameraService()
    let motionMonitor = MotionMonitor()
    let voiceInputService = VoiceInputService()
    private let guidanceEngine = GuidanceEngine()
    private let speechService = SpeechService()
    private let frameExtractor = FrameExtractor()

    // Camera state
    var authorizationState: CameraAuthorizationState = .notDetermined
    var zoomFactor: Double = 1.0
    var evBias: Double = 0.0
    var isFrontCamera: Bool = false
    var showGrid: Bool = true
    var showEVSlider: Bool = false
    var focusIndicatorPoint: CGPoint?

    // AI guidance state
    var isLiveAIModeEnabled: Bool = false
    var isVoiceEnabled: Bool = true
    var autoIntervalSeconds: Double = 4.0
    var maxAutoRequestsPerSession: Int = 30

    var isAnalyzing: Bool = false
    var latestGuidance: GuidanceResult?
    var errorMessage: String?
    var sessionRequestCount: Int = 0

    // Captured photo & review state
    var lastCapturedImage: UIImage?
    var isReviewSheetPresented: Bool = false
    var postReviewGuidance: GuidanceResult?
    var isReviewingPhoto: Bool = false
    var captureFlashOpacity: Double = 0

    // Ask AI prompt sheet
    var isAskSheetPresented: Bool = false
    var customQuestion: String = ""

    // Reference shot imitation overlay
    var referenceImage: UIImage?
    var referenceImageData: Data?
    var referenceOpacity: Double = 0.30

    private var autoLoopTask: Task<Void, Never>?
    private var lastLumaSignature: Double?
    private var lastWasReadyToShoot: Bool = false

    func onAppear() async {
        authorizationState = await cameraService.checkAuthorization()
        if authorizationState == .authorized {
            cameraService.startSession()
        }
        motionMonitor.start()
    }

    func onDisappear() {
        stopAutoLoop()
        cameraService.stopSession()
        motionMonitor.stop()
        speechService.stop()
        voiceInputService.stopRecording()
    }

    func setReferenceImage(_ image: UIImage) {
        referenceImage = image
        referenceImageData = frameExtractor.compressImage(image, maxDimension: 512, jpegQuality: 0.65)
        HapticService.lightTap()
    }

    func clearReferenceImage() {
        referenceImage = nil
        referenceImageData = nil
        HapticService.lightTap()
    }

    func updateExtractionOptions(from provider: AIProviderConfig?) {
        guard let provider else { return }
        cameraService.updateExtractionOptions(
            maxDimension: provider.imageMaxDimension,
            jpegQuality: provider.jpegQuality
        )
    }

    func toggleLiveAIMode(provider: AIProviderConfig?, preset: PromptPreset?) {
        isLiveAIModeEnabled.toggle()
        HapticService.lightTap()
        if isLiveAIModeEnabled {
            guard provider != nil else {
                isLiveAIModeEnabled = false
                errorMessage = "请先在右上角设置中配置至少一个 OpenAI 或 Anthropic 接口。"
                return
            }
            startAutoLoop(provider: provider, preset: preset)
        } else {
            stopAutoLoop()
        }
    }

    func syncAutoLoop(provider: AIProviderConfig?, preset: PromptPreset?) {
        guard isLiveAIModeEnabled else { return }
        stopAutoLoop()
        startAutoLoop(provider: provider, preset: preset)
    }

    private func startAutoLoop(provider: AIProviderConfig?, preset: PromptPreset?) {
        guard let provider else { return }
        let snapshot = provider.makeSnapshot()
        let prompt = preset?.systemPrompt ?? PromptPreset.defaultPresets[0].systemPrompt
        updateExtractionOptions(from: provider)

        autoLoopTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.runAutoTick(snapshot: snapshot, systemPrompt: prompt)
                try? await Task.sleep(for: .seconds(max(2.0, self.autoIntervalSeconds)))
            }
        }
    }

    private func stopAutoLoop() {
        autoLoopTask?.cancel()
        autoLoopTask = nil
        Task {
            await guidanceEngine.cancelActiveRequest()
        }
    }

    private func runAutoTick(snapshot: AIProviderSnapshot, systemPrompt: String) async {
        guard isLiveAIModeEnabled else { return }
        // Only send when hand is reasonably steady.
        guard motionMonitor.isSteady else { return }

        guard let frame = currentFrameForAnalysis() else { return }

        // Basic scene-change pre-filter when we already have a recent result.
        if let prevLuma = lastLumaSignature,
           latestGuidance != nil,
           abs(frame.lumaSignature - prevLuma) < 0.015 {
            // Still allow periodic refresh if enough time passed; skip only tiny micro-changes.
        }
        lastLumaSignature = frame.lumaSignature

        await performAnalysis(
            snapshot: snapshot,
            frame: frame,
            systemPrompt: systemPrompt,
            userQuestion: nil,
            isAutoTrigger: true
        )
    }

    func analyzeOnce(provider: AIProviderConfig?, preset: PromptPreset?, question: String? = nil) async {
        guard let provider else {
            errorMessage = "请先在设置中配置 OpenAI 或 Anthropic 接口。"
            return
        }

        updateExtractionOptions(from: provider)
        let snapshot = provider.makeSnapshot()
        let prompt = preset?.systemPrompt ?? PromptPreset.defaultPresets[0].systemPrompt

        guard let frame = currentFrameForAnalysis() else {
            errorMessage = "尚未获取到取景画面，请稍候重试。"
            return
        }

        await performAnalysis(
            snapshot: snapshot,
            frame: frame,
            systemPrompt: prompt,
            userQuestion: question,
            isAutoTrigger: false
        )
    }

    private func currentFrameForAnalysis() -> ExtractedFrame? {
        if let live = cameraService.latestFrame() {
            return live
        }
        #if targetEnvironment(simulator)
        let mock = CameraService.makeSimulatorMockPhoto()
        if let data = frameExtractor.compressImage(mock, maxDimension: 512, jpegQuality: 0.7) {
            return ExtractedFrame(jpegData: data, faceCount: 0, lumaSignature: 0.5)
        }
        #endif
        return nil
    }

    private func performAnalysis(
        snapshot: AIProviderSnapshot,
        frame: ExtractedFrame,
        systemPrompt: String,
        userQuestion: String?,
        isAutoTrigger: Bool
    ) async {
        isAnalyzing = true
        errorMessage = nil

        let context = CameraContext(
            zoomFactor: zoomFactor,
            evBias: evBias,
            rollDegrees: motionMonitor.rollDegrees,
            pitchDegrees: motionMonitor.pitchDegrees,
            faceCount: frame.faceCount,
            isFrontCamera: isFrontCamera
        )

        do {
            if let result = try await guidanceEngine.analyze(
                snapshot: snapshot,
                imageData: frame.jpegData,
                referenceImageData: referenceImageData,
                context: context,
                systemPrompt: systemPrompt,
                userQuestion: userQuestion,
                isAutoTrigger: isAutoTrigger,
                cooldownSeconds: autoIntervalSeconds,
                maxAutoRequestsPerSession: maxAutoRequestsPerSession
            ) {
                latestGuidance = result
                sessionRequestCount = await guidanceEngine.currentSessionCount()

                if result.readyToShoot && !lastWasReadyToShoot {
                    HapticService.readyToShoot()
                }
                lastWasReadyToShoot = result.readyToShoot
                speechService.speak(result.speechTip, enabled: isVoiceEnabled)
            }
        } catch is CancellationError {
            // Expected when superseded by a newer frame.
        } catch {
            errorMessage = error.localizedDescription
            if isAutoTrigger {
                isLiveAIModeEnabled = false
                stopAutoLoop()
            }
        }

        isAnalyzing = false
    }

    func setZoom(_ factor: Double) {
        zoomFactor = factor
        cameraService.setZoom(factor: factor)
        HapticService.lightTap()
    }

    func setEVBias(_ bias: Double) {
        evBias = bias
        cameraService.setExposureBias(bias)
    }

    func switchCamera() async {
        HapticService.lightTap()
        isFrontCamera = await cameraService.switchCamera()
        zoomFactor = 1.0
        evBias = 0.0
    }

    func focus(devicePoint: CGPoint, viewPoint: CGPoint) {
        cameraService.focusAndExpose(at: devicePoint)
        focusIndicatorPoint = viewPoint
        HapticService.lightTap()

        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if focusIndicatorPoint == viewPoint {
                focusIndicatorPoint = nil
            }
        }
    }

    func capturePhoto() async {
        HapticService.shutter()
        captureFlashOpacity = 0.85
        withAnimation(.easeOut(duration: 0.22)) {
            captureFlashOpacity = 0
        }

        do {
            let image = try await cameraService.capturePhoto()
            lastCapturedImage = image
            postReviewGuidance = nil
            try? await cameraService.saveToPhotoLibrary(image)
        } catch {
            errorMessage = "拍照失败：\(error.localizedDescription)"
        }
    }

    func reviewLastPhoto(provider: AIProviderConfig?, preset: PromptPreset?) async {
        guard let image = lastCapturedImage else { return }
        guard let provider else {
            errorMessage = "请先在设置中配置 OpenAI 或 Anthropic 接口。"
            return
        }
        guard let jpegData = frameExtractor.compressImage(image, maxDimension: 1024, jpegQuality: 0.78) else {
            return
        }

        isReviewingPhoto = true
        let snapshot = provider.makeSnapshot()
        let prompt = preset?.systemPrompt ?? PromptPreset.defaultPresets[0].systemPrompt

        do {
            postReviewGuidance = try await guidanceEngine.reviewPhoto(
                snapshot: snapshot,
                imageData: jpegData,
                systemPrompt: prompt
            )
        } catch {
            errorMessage = error.localizedDescription
        }
        isReviewingPhoto = false
    }
}
