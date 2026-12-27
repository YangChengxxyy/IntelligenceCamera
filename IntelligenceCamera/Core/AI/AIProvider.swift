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
    【评分标尺（严格执行，禁止随意给 75 分）】：
    - 0~59：存在明显硬伤（严重倾斜、主体模糊/偏出、逆光死黑、杂物严重抢镜）
    - 60~74：能看清主体但构图平庸、缺层次、边缘切边或焦段/机位不佳
    - 75~84：主体明确、构图较稳，只需 1 步微调即可出片
    - 85~100：构图、光影、主体突出度与画面干净度俱佳，可立即按快门（ready_to_shoot = true）

    【输出约束】：
    你必须严格输出单个合法的 JSON 对象（不要输出 Markdown 外的任何解释），字段如下：
    {
      "score": 0到100的整数,
      "ready_to_shoot": 布尔值，当 score >= 85 时为 true,
      "speech_tip": "不超过18字的简短口语化中文物理动作指令（如'放低机位切2x避开右侧路人'，严禁空话）",
      "direction": "none | move_left | move_right | move_up | move_down | step_back | step_closer",
      "tilt": "none | tilt_up | tilt_down | level_left | level_right",
      "camera_action": {
        "zoom_factor": 可选数字(0.5/1.0/1.5/2.0/3.0，需要变焦时果断给目标值，否则 null),
        "ev_bias": 可选数字(-1.5到1.5之间，逆光暗则正值、高光过曝则负值，否则 null)
      },
      "best_crop_box": {
        "x": 0.0到1.0之间（推荐最佳构图框左上角归一化X坐标）,
        "y": 0.0到1.0之间（推荐最佳构图框左上角归一化Y坐标）,
        "width": 0.2到1.0之间（宽度比例）,
        "height": 0.2到1.0之间（高度比例）
      },
      "focus_point": {
        "x": 0.0到1.0之间（最应对焦的主体/眼睛归一化X坐标）,
        "y": 0.0到1.0之间（最应对焦的主体/眼睛归一化Y坐标）
      },
      "pose_guide": {
        "pose_id": "none | standing_slim | look_back | lean_wall | seated_cafe | half_body_chin | walking_candid（画面中有人物时必须选最适合当前场景的姿势，无人物则为 none）",
        "model_tip": "直接告诉模特怎么摆动作的一句简短中文（不超过18字，无人物则为空字符串）",
        "anchor_box": {
          "x": 0.0到1.0之间（建议模特人物线框放置的左上角X）,
          "y": 0.0到1.0之间（建议模特人物线框放置的左上角Y）,
          "width": 0.25到0.95之间（线框宽度比例）,
          "height": 0.35到0.95之间（线框高度比例）
        }
      },
      "issues": ["最多3条具体画面硬伤或改进点"]
    }
    注意：请务必尽量准确标出画面中最有美感的构图框 best_crop_box、主体对焦点 focus_point；只要画面里出现人物，必须给出最搭场景的 pose_guide 模特动作线框与口令。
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
        用户刚刚拍完这张成片，请你作为资深图片编辑进行严格质检（禁止空泛夸奖）：
        1. 检查硬伤：是否闭眼/表情僵硬、关键主体脱焦模糊、地平线倾斜、高光过曝死白或暗部死黑、边缘杂物切边。
        2. 给出结论：在 speech_tip 中明确告知“可直接出片”或“建议重拍 + 最关键的 1 步修正动作”。
        3. 在 issues 数组中列出最多 3 条具体诊断（含二次裁剪或后期调色建议，如“右侧裁掉15%杂物”“压暗高光并提亮阴影”）。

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
