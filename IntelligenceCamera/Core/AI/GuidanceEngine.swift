import Foundation

actor GuidanceEngine {
    private var activeTask: Task<GuidanceResult, Error>?
    private var lastRequestDate: Date = .distantPast
    private var sessionRequestCount: Int = 0

    func resetSessionCount() {
        sessionRequestCount = 0
    }

    func currentSessionCount() -> Int {
        sessionRequestCount
    }

    func cancelActiveRequest() {
        activeTask?.cancel()
        activeTask = nil
    }

    func analyze(
        snapshot: AIProviderSnapshot,
        imageData: Data,
        referenceImageData: Data?,
        context: CameraContext,
        systemPrompt: String,
        userQuestion: String?,
        isAutoTrigger: Bool,
        cooldownSeconds: TimeInterval,
        maxAutoRequestsPerSession: Int
    ) async throws -> GuidanceResult? {
        if isAutoTrigger {
            if sessionRequestCount >= maxAutoRequestsPerSession {
                return nil
            }
            if Date().timeIntervalSince(lastRequestDate) < cooldownSeconds {
                return nil
            }
        }

        activeTask?.cancel()
        lastRequestDate = Date()

        let provider = AIProviderFactory.makeProvider(for: snapshot)
        let task = Task<GuidanceResult, Error> {
            try Task.checkCancellation()
            return try await provider.analyzeFrame(
                imageData: imageData,
                referenceImageData: referenceImageData,
                context: context,
                systemPrompt: systemPrompt,
                userQuestion: userQuestion
            )
        }
        activeTask = task

        let result = try await task.value
        sessionRequestCount += 1
        return result
    }

    func reviewPhoto(
        snapshot: AIProviderSnapshot,
        imageData: Data,
        systemPrompt: String
    ) async throws -> GuidanceResult {
        let provider = AIProviderFactory.makeProvider(for: snapshot)
        return try await provider.reviewPhoto(imageData: imageData, systemPrompt: systemPrompt)
    }
}
