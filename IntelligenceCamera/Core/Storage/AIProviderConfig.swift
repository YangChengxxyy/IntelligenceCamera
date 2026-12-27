import Foundation
import SwiftData

enum AIProtocolType: String, CaseIterable, Codable, Identifiable, Sendable {
    case openAI = "openai"
    case anthropic = "anthropic"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openAI: return "OpenAI 兼容协议"
        case .anthropic: return "Anthropic 原生协议"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com"
        }
    }

    var defaultModelName: String {
        switch self {
        case .openAI: return "gpt-4o-mini"
        case .anthropic: return "claude-3-5-haiku-latest"
        }
    }

    var baseURLHint: String {
        switch self {
        case .openAI: return "例如 https://api.openai.com/v1 或 http://192.168.1.x:11434/v1"
        case .anthropic: return "例如 https://api.anthropic.com 或兼容中转地址"
        }
    }
}

@Model
final class AIProviderConfig {
    @Attribute(.unique) var id: UUID
    var name: String
    var protocolTypeRaw: String
    var baseURL: String
    var modelName: String
    var maxTokens: Int
    var imageMaxDimension: Int
    var jpegQuality: Double
    var timeoutSeconds: Double
    var isActive: Bool
    var isReviewDefault: Bool = false
    var createdAt: Date

    var protocolType: AIProtocolType {
        get { AIProtocolType(rawValue: protocolTypeRaw) ?? .openAI }
        set { protocolTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        protocolType: AIProtocolType = .openAI,
        baseURL: String? = nil,
        modelName: String? = nil,
        maxTokens: Int = 1024,
        imageMaxDimension: Int = 512,
        jpegQuality: Double = 0.65,
        timeoutSeconds: Double = 30,
        isActive: Bool = false,
        isReviewDefault: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.protocolTypeRaw = protocolType.rawValue
        self.baseURL = baseURL ?? protocolType.defaultBaseURL
        self.modelName = modelName ?? protocolType.defaultModelName
        self.maxTokens = maxTokens
        self.imageMaxDimension = imageMaxDimension
        self.jpegQuality = jpegQuality
        self.timeoutSeconds = timeoutSeconds
        self.isActive = isActive
        self.isReviewDefault = isReviewDefault
        self.createdAt = createdAt
    }

    func makeSnapshot() -> AIProviderSnapshot {
        AIProviderSnapshot(
            id: id,
            name: name,
            protocolType: protocolType,
            baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            modelName: modelName.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: KeychainStore.read(for: id).trimmingCharacters(in: .whitespacesAndNewlines),
            maxTokens: maxTokens,
            imageMaxDimension: imageMaxDimension,
            jpegQuality: jpegQuality,
            timeoutSeconds: timeoutSeconds
        )
    }
}
