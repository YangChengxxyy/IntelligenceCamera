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

struct NormalizedRect: Codable, Sendable, Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    var isValid: Bool {
        width >= 0.12 && width <= 1.0 &&
        height >= 0.12 && height <= 1.0 &&
        x >= 0.0 && y >= 0.0 &&
        (x + width) <= 1.05 && (y + height) <= 1.05
    }

    var clamped: NormalizedRect {
        let cx = min(max(x, 0.0), 0.88)
        let cy = min(max(y, 0.0), 0.88)
        let cw = min(max(width, 0.12), 1.0 - cx)
        let ch = min(max(height, 0.12), 1.0 - cy)
        return NormalizedRect(x: cx, y: cy, width: cw, height: ch)
    }

    var centerPoint: NormalizedPoint {
        NormalizedPoint(x: x + width / 2.0, y: y + height / 2.0)
    }

    /// Suggested relative zoom multiplier to fill the viewfinder with this crop box.
    var impliedZoomMultiplier: Double {
        let dominantSpan = max(width, height)
        guard dominantSpan > 0.2, dominantSpan < 0.9 else { return 1.0 }
        return min(max(1.0 / dominantSpan, 1.0), 3.0)
    }
}

struct NormalizedPoint: Codable, Sendable, Equatable {
    let x: Double
    let y: Double

    var clamped: NormalizedPoint {
        NormalizedPoint(x: min(max(x, 0.05), 0.95), y: min(max(y, 0.05), 0.95))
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

enum PoseTemplateID: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case standingSlim = "standing_slim"
    case lookBack = "look_back"
    case leanWall = "lean_wall"
    case seatedCafe = "seated_cafe"
    case halfBodyChin = "half_body_chin"
    case walkingCandid = "walking_candid"

    var id: String { rawValue }

    static var selectablePoses: [PoseTemplateID] {
        allCases.filter { $0 != .none }
    }

    var displayName: String {
        switch self {
        case .none: return "关闭"
        case .standingSlim: return "显高站姿"
        case .lookBack: return "侧身回头"
        case .leanWall: return "靠墙慵懒"
        case .seatedCafe: return "探店坐姿"
        case .halfBodyChin: return "半身托腮"
        case .walkingCandid: return "抓拍迈步"
        }
    }

    var defaultModelTip: String {
        switch self {
        case .none: return ""
        case .standingSlim: return "重心放后脚，前脚脚尖微点地，单手轻叉腰显腿长"
        case .lookBack: return "身体侧转45°，肩线放松，微回头看镜头微笑"
        case .leanWall: return "单肩轻靠墙面，双腿自然交叉，视线微偏镜头"
        case .seatedCafe: return "斜坐45°，腿部向镜头斜前方延伸，单手轻撑桌面"
        case .halfBodyChin: return "头微侧倾，单手轻托下巴或轻撩耳侧发丝"
        case .walkingCandid: return "自然向前迈步，身体微侧，保持松弛动态感"
        }
    }

    var nextPose: PoseTemplateID {
        let list = Self.selectablePoses
        guard let idx = list.firstIndex(of: self) else { return .standingSlim }
        return list[(idx + 1) % list.count]
    }
}

struct PoseGuidance: Codable, Sendable, Equatable {
    let poseID: PoseTemplateID
    let modelTip: String
    let anchorBox: NormalizedRect?

    enum CodingKeys: String, CodingKey {
        case poseID = "pose_id"
        case modelTip = "model_tip"
        case anchorBox = "anchor_box"
    }
}

struct GuidanceResult: Sendable, Equatable {
    let score: Int
    let readyToShoot: Bool
    let speechTip: String
    let direction: GuidanceDirection
    let tilt: GuidanceTilt
    let cameraAction: CameraActionSuggestion?
    let bestCropBox: NormalizedRect?
    let focusPoint: NormalizedPoint?
    let poseGuide: PoseGuidance?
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
