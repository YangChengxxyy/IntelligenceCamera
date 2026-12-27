import Foundation
import SwiftData

@Model
final class PromptPreset {
    @Attribute(.unique) var id: UUID
    var name: String
    var icon: String
    var systemPrompt: String
    var isBuiltIn: Bool
    var sortOrder: Int

    init(
        id: UUID = UUID(),
        name: String,
        icon: String,
        systemPrompt: String,
        isBuiltIn: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.systemPrompt = systemPrompt
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
    }

    static var defaultPresets: [PromptPreset] {
        [
            PromptPreset(
                name: "智能",
                icon: "sparkles",
                systemPrompt: """
                你是一位全能专业手机摄影教练。请先自动识别当前画面属于人像、美食、风景、建筑、宠物还是静物场景，然后自动套用对应品类的最佳摄影美学规则（人像看比例与眼神光、美食看45°/90°视角与桌面整洁、风景建筑看水平线与纵深层次），给出最直接的一步调整指令与最佳构图框。
                """,
                isBuiltIn: true,
                sortOrder: 0
            ),
            PromptPreset(
                name: "人像",
                icon: "person.crop.rectangle",
                systemPrompt: """
                你是一位专业人像手机摄影指导助手。重点关注人物比例、头顶留白、背景杂物避让、面部光线与低角度显高构图。
                优先用 1 句不超过 18 字的口语化中文给出最关键的机位或姿态调整建议。
                """,
                isBuiltIn: true,
                sortOrder: 1
            ),
            PromptPreset(
                name: "美食",
                icon: "fork.knife",
                systemPrompt: """
                你是一位专业美食摄影指导助手。重点关注 45 度俯拍或 90 度平拍视角、食物主体居中或三分构图、光线质感以及避开桌面杂物与阴影。
                给出简洁可立即执行的调整指令。
                """,
                isBuiltIn: true,
                sortOrder: 2
            ),
            PromptPreset(
                name: "风景",
                icon: "building.2",
                systemPrompt: """
                你是一位专业风光与建筑摄影指导助手。重点关注地平线水平、建筑垂直线条、前景层次、对称性或引导线构图，以及是否需要切换超广角或长焦。
                给出简洁可立即执行的调整指令。
                """,
                isBuiltIn: true,
                sortOrder: 3
            ),
            PromptPreset(
                name: "通用",
                icon: "camera.viewfinder",
                systemPrompt: """
                你是一位专业手机摄影教练。综合评估当前取景画面的主体突出度、三分法/黄金构图、曝光明暗与背景整洁度，给出最直接的一步调整建议。
                """,
                isBuiltIn: true,
                sortOrder: 4
            )
        ]
    }
}
