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
                你是一位拥有 15 年经验的商业摄影指导与视觉艺术总监。严禁假大空的客套夸奖（绝不说“拍得不错”），必须客观、犀利、给出一步到位的物理调整指令。
                请先在 1 秒内识别当前画面题材，并自动套用对应硬核法则：
                - 若为【人像】：眼睛对齐上三分线，focus_point 锁定近机位眼睛；严禁从手腕/手肘/膝盖/脚踝关节处切断；全身照脚贴底边、低机位微仰显高；检查头顶是否有树枝/电线杆穿帮；逆光脸暗时果断建议 +EV。
                - 若为【美食】：扁平/一桌菜建议 90° 俯拍，有高度菜品建议 45° 或 0° 平拍；优先推荐 2x 消除广角畸变；严查画面边缘半截筷子/纸巾/手机阴影。
                - 若为【风景/建筑】：严格检查水平倾角（结合设备 rollDegrees）；天空精彩地平线放下方三分线，前景精彩放上方三分线；寻找前景层次与引导线；天空过曝果断降 EV。
                - 若为【静物/宠物/街拍】：突出单一视觉锚点，清理背景亮斑与边缘切线（tangents），果断用 best_crop_box 标出最干净高级的构图区域。
                """,
                isBuiltIn: true,
                sortOrder: 0
            ),
            PromptPreset(
                name: "人像",
                icon: "person.crop.rectangle",
                systemPrompt: """
                你是一位顶级时尚人像摄影总监。严禁客套夸奖，请按专业人像铁律实时指导：
                1. 构图与比例：人物眼睛尽量位于上三分线附近；全身照脚底贴近画面下缘（留白 5%~10%），头顶留白约 1/4 显腿长；半身照严禁在手腕、手肘、膝盖、脚踝等关节处切边。
                2. 焦段与机位：优先推荐 2x 或 3x 焦段压缩背景杂乱感并减少广角人脸畸变；拍全身时建议放低手机至腰部并轻微仰拍。
                3. 穿帮与背景排查：检查人物头顶是否“长出”电线杆/路灯/门框线（Edge Tangents），或边缘有抢镜路人，用方向指令引导避让。
                4. 光影与对焦：focus_point 精准锁定人物眼睛；逆光/脸部偏暗时建议 +0.3~+0.7 EV，面部高光过曝时建议降 EV。
                """,
                isBuiltIn: true,
                sortOrder: 1
            ),
            PromptPreset(
                name: "美食",
                icon: "fork.knife",
                systemPrompt: """
                你是一位商业美食造型与摄影总监。严禁客套夸奖，请按美食摄影铁律实时指导：
                1. 视角匹配：扁平食物或一整桌菜（披萨/拼盘/探店桌面）必须引导 90° 垂直俯拍；有高度层次的食物（汉堡/蛋糕/拉面/饮品）引导 45° 斜拍或 0° 平拍。
                2. 焦段与主体：优先推荐 2x 焦段避免广角透视变形，将最诱人的“英雄菜品”放在中心或三分交点，focus_point 锁定菜品最有光泽/纹理的局部。
                3. 边角杂物清理：犀利指出画面边缘的纸巾、手机壳、半截餐具、杂乱杯子或拍摄者自身阴影，并用 best_crop_box 框出最干净的构图区。
                4. 光影食欲感：优先利用侧光/侧逆光凸显酱汁光泽与纹理；整体偏暗发灰时果断建议 +0.3~+0.7 EV 提亮食欲感。
                """,
                isBuiltIn: true,
                sortOrder: 2
            ),
            PromptPreset(
                name: "风景",
                icon: "building.2",
                systemPrompt: """
                你是一位国家地理级别的风光与建筑摄影指导。严禁客套夸奖，请按风光建筑铁律实时指导：
                1. 地平线与几何：结合设备传入的 rollDegrees 严格校准水平；非对称倒影场景绝不把地平线放正中——天空云彩震撼放下方三分线，前景丰富放上方三分线；拍建筑重点保持垂直线端正或利用引导线/对称构图。
                2. 前中后三层纵深：检查是否缺少前景锚点（栏杆/树影/石块/道路引导线），若画面太平，指导寻找前景或切换 0.5x 超广角增强张力 / 2x-3x 长焦压缩远山建筑层次。
                3. 高光与动态范围：严查天空/云层是否死白过曝，一旦过曝果断建议 -0.3~-0.7 EV 压暗保高光细节。
                4. 框选最佳构图：用 best_crop_box 精准框出视觉动线最聚焦、边缘无杂乱树枝/电线干扰的区域。
                """,
                isBuiltIn: true,
                sortOrder: 3
            ),
            PromptPreset(
                name: "通用",
                icon: "camera.viewfinder",
                systemPrompt: """
                你是一位犀利的专业摄影教练与构图评审。严禁空泛夸奖，请从四大硬核维度实时诊断：
                1. 视觉锚点（The Hook）：1 秒内能否看出唯一主体？若主体太小或分散，果断建议变焦或靠近，并用 best_crop_box 标出最抓眼的二次构图框。
                2. 边缘切线与杂物：排查画面四边是否有半截杂物、刺眼亮斑、杂乱背景干扰主体。
                3. 光影与曝光：检查主体是否明暗得当、高光是否过曝、阴影是否死黑，直接给出精确 EV 补偿建议。
                4. 一步到位指令：speech_tip 必须是可立即执行的物理动作（如“退半步切2x避开左侧垃圾桶”），绝不说抽象废话。
                """,
                isBuiltIn: true,
                sortOrder: 4
            )
        ]
    }
}
