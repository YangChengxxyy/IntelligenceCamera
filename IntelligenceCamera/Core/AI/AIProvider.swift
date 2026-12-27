import Foundation
import UIKit

protocol AIProvider: Sendable {
    var snapshot: AIProviderSnapshot { get }

    func analyzeFrame(
        imageData: Data,
        referenceImageData: Data?,
        context: CameraContext,
        systemPrompt: String,
        userQuestion: String?
    ) async throws -> GuidanceResult

    func reviewPhoto(
        imageData: Data,
        systemPrompt: String
    ) async throws -> GuidanceResult

    func testConnection() async throws -> String
}

enum AIProviderFactory {
    static func makeProvider(for snapshot: AIProviderSnapshot) -> any AIProvider {
        switch snapshot.protocolType {
        case .openAI:
            return OpenAICompatibleProvider(snapshot: snapshot)
        case .anthropic:
            return AnthropicProvider(snapshot: snapshot)
        }
    }
}

enum AIPromptBuilder {
    static let jsonSchemaInstruction = """
    你必须严格输出单个合法的 JSON 对象（不要包含 Markdown 代码块外的多余说明），字段定义如下：
    {
      "score": 0到100的整数，表示当前画面构图与光线综合评分,
      "ready_to_shoot": 布尔值，当 score >= 85 时为 true,
      "speech_tip": "不超过18字的简短口语化中文指导，适合直接语音播报",
      "direction": "none | move_left | move_right | move_up | move_down | step_back | step_closer",
      "tilt": "none | tilt_up | tilt_down | level_left | level_right",
      "camera_action": {
        "zoom_factor": 可选数字(如 0.5, 1.0, 1.5, 2.0, 3.0，根据需要果断给出目标焦段，无需调整则为 null),
        "ev_bias": 可选数字(-1.5到1.5之间，暗则加正值、过曝则给负值，无需调整则为 null)
      },
      "best_crop_box": {
        "x": 0.0到1.0之间（左上角归一化X坐标）,
        "y": 0.0到1.0之间（左上角归一化Y坐标）,
        "width": 0.2到1.0之间（推荐最佳构图框宽度比例）,
        "height": 0.2到1.0之间（推荐最佳构图框高度比例）
      },
      "focus_point": {
        "x": 0.0到1.0之间（最应该对焦的主体归一化X坐标）,
        "y": 0.0到1.0之间（最应该对焦的主体归一化Y坐标）
      },
      "issues": ["最多3条简短画面问题"]
    }
    注意：请务必尽量标出画面中最有美感的构图区域 best_crop_box（如果当前满屏构图已经很好，可给接近满屏的框如 x:0.05, y:0.05, width:0.9, height:0.9）以及主体对焦点 focus_point。
    """

    static func buildLiveSystemPrompt(userPreset: String) -> String {
        """
        \(userPreset.trimmingCharacters(in: .whitespacesAndNewlines))

        \(jsonSchemaInstruction)
        """
    }

    static func buildLiveUserPrompt(
        context: CameraContext,
        userQuestion: String?,
        hasReferenceImage: Bool = false
    ) -> String {
        var parts = [context.summaryText]
        if hasReferenceImage {
            parts.append("我提供了两张图：第 1 张是用户想模仿的【参考样片】，第 2 张是【当前实时取景画面】。请对比两者的构图、景别、机位角度与主体位置，指导用户如何调整以复刻参考图效果。")
        }
        if let question = userQuestion?.trimmingCharacters(in: .whitespacesAndNewlines), !question.isEmpty {
            parts.append("用户当前提问：\(question)")
        } else if !hasReferenceImage {
            parts.append("请分析当前取景画面，给出最关键的 1~2 步调整建议。")
        }
        return parts.joined(separator: "\n")
    }

    static func buildPostReviewSystemPrompt(userPreset: String) -> String {
        """
        \(userPreset.trimmingCharacters(in: .whitespacesAndNewlines))
        用户刚刚拍完这张照片，请你作为摄影质检助手快速点评：检查是否存在闭眼、对焦模糊、地平线倾斜、过曝/逆光或杂物干扰，判断是否需要重拍。

        \(jsonSchemaInstruction)
        """
    }

    /// Generates a tiny 32x32 JPEG image for verifying that the configured endpoint supports Vision inputs.
    static func makeTinyTestJPEG() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32))
        let image = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
            UIColor.systemYellow.setFill()
            ctx.fill(CGRect(x: 8, y: 8, width: 16, height: 16))
        }
        return image.jpegData(compressionQuality: 0.7) ?? Data()
    }
}
