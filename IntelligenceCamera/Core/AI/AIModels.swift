import Foundation

struct AIProviderSnapshot: Sendable, Equatable {
    let id: UUID
    let name: String
    let protocolType: AIProtocolType
    let baseURL: String
    let modelName: String
    let apiKey: String
    let maxTokens: Int
    let imageMaxDimension: Int
    let jpegQuality: Double
    let timeoutSeconds: Double
}

struct CameraContext: Sendable {
    let zoomFactor: Double
    let evBias: Double
    let rollDegrees: Double
    let pitchDegrees: Double
    let faceCount: Int
    let isFrontCamera: Bool

    var summaryText: String {
        let cameraLabel = isFrontCamera ? "前置镜头" : "后置镜头"
        return String(
            format: "当前参数：%@，焦段 %.1fx，曝光补偿 %+.1f EV，水平倾角 %.1f°，俯仰角 %.1f°，检测到人脸 %d 个。",
            cameraLabel, zoomFactor, evBias, rollDegrees, pitchDegrees, faceCount
        )
    }
}

enum GuidanceDirection: String, Codable, Sendable {
    case none
    case moveLeft = "move_left"
    case moveRight = "move_right"
    case moveUp = "move_up"
    case moveDown = "move_down"
    case stepBack = "step_back"
    case stepCloser = "step_closer"

    var symbolName: String? {
        switch self {
        case .none: return nil
        case .moveLeft: return "arrow.left.circle.fill"
        case .moveRight: return "arrow.right.circle.fill"
        case .moveUp: return "arrow.up.circle.fill"
        case .moveDown: return "arrow.down.circle.fill"
        case .stepBack: return "arrow.down.backward.and.arrow.up.forward.circle.fill"
        case .stepCloser: return "arrow.up.forward.and.arrow.down.backward.circle.fill"
        }
    }

    var label: String? {
        switch self {
        case .none: return nil
        case .moveLeft: return "向左移"
        case .moveRight: return "向右移"
        case .moveUp: return "抬高机位"
        case .moveDown: return "放低机位"
        case .stepBack: return "往后退一步"
        case .stepCloser: return "靠近一点"
        }
    }
}

enum GuidanceTilt: String, Codable, Sendable {
    case none
    case tiltUp = "tilt_up"
    case tiltDown = "tilt_down"
    case levelLeft = "level_left"
    case levelRight = "level_right"

    var label: String? {
        switch self {
        case .none: return nil
        case .tiltUp: return "镜头微仰"
        case .tiltDown: return "镜头微俯"
        case .levelLeft: return "向左调平"
        case .levelRight: return "向右调平"
        }
    }
}

struct CameraActionSuggestion: Codable, Sendable, Equatable {
    let zoomFactor: Double?
    let evBias: Double?

    enum CodingKeys: String, CodingKey {
        case zoomFactor = "zoom_factor"
        case evBias = "ev_bias"
    }
}

struct GuidanceResult: Sendable, Equatable {
    let score: Int
    let readyToShoot: Bool
    let speechTip: String
    let direction: GuidanceDirection
    let tilt: GuidanceTilt
    let cameraAction: CameraActionSuggestion?
    let issues: [String]
    let latencyMs: Int
    let timestamp: Date
}

enum AIProviderError: LocalizedError, Sendable {
    case invalidURL(String)
    case missingModel
    case missingAPIKey
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case decodingFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let raw):
            return "接口地址无效：\(raw)"
        case .missingModel:
            return "请先填写模型名称（Model Name）。"
        case .missingAPIKey:
            return "当前接口缺少 API Key，请在设置中配置。"
        case .httpError(let code, let message):
            let trimmed = String(message.prefix(200))
            return "接口返回错误 (HTTP \(code))：\(trimmed)"
        case .emptyResponse:
            return "模型未返回有效文本内容。"
        case .decodingFailed(let detail):
            return "响应解析失败：\(detail)"
        }
    }
}
