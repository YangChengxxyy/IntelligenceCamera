import Foundation

enum GuidanceParser {
    private struct RawGuidancePayload: Decodable {
        let score: Int?
        let readyToShoot: Bool?
        let speechTip: String?
        let direction: String?
        let tilt: String?
        let cameraAction: CameraActionSuggestion?
        let bestCropBox: NormalizedRect?
        let focusPoint: NormalizedPoint?
        let issues: [String]?

        enum CodingKeys: String, CodingKey {
            case score
            case readyToShoot = "ready_to_shoot"
            case speechTip = "speech_tip"
            case direction
            case tilt
            case cameraAction = "camera_action"
            case bestCropBox = "best_crop_box"
            case focusPoint = "focus_point"
            case issues
        }
    }

    static func parse(rawText: String, latencyMs: Int) -> GuidanceResult {
        let cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        if let jsonString = extractJSONObject(from: cleaned),
           let data = jsonString.data(using: .utf8),
           let payload = try? JSONDecoder().decode(RawGuidancePayload.self, from: data) {
            let clampedScore = min(max(payload.score ?? 70, 0), 100)
            let ready = payload.readyToShoot ?? (clampedScore >= 85)
            let tip = (payload.speechTip ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let finalTip = tip.isEmpty ? (ready ? "构图不错，可以拍了" : "微调机位试试") : tip

            let validBox: NormalizedRect? = {
                guard let box = payload.bestCropBox, box.isValid else { return nil }
                return box.clamped
            }()

            let validFocus = payload.focusPoint?.clamped

            return GuidanceResult(
                score: clampedScore,
                readyToShoot: ready,
                speechTip: finalTip,
                direction: GuidanceDirection(rawValue: payload.direction ?? "none") ?? .none,
                tilt: GuidanceTilt(rawValue: payload.tilt ?? "none") ?? .none,
                cameraAction: sanitizeAction(payload.cameraAction),
                bestCropBox: validBox,
                focusPoint: validFocus,
                issues: (payload.issues ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                latencyMs: latencyMs,
                timestamp: .now
            )
        }

        // Graceful degradation when a model returns partial/truncated JSON or plain text.
        if let partialTip = extractStringField("speech_tip", from: cleaned), !partialTip.isEmpty {
            return GuidanceResult(
                score: 70,
                readyToShoot: false,
                speechTip: partialTip,
                direction: .none,
                tilt: .none,
                cameraAction: nil,
                bestCropBox: nil,
                focusPoint: nil,
                issues: [],
                latencyMs: latencyMs,
                timestamp: .now
            )
        }

        let condensed = cleaned
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let shortTip = String(condensed.prefix(48))

        return GuidanceResult(
            score: 70,
            readyToShoot: false,
            speechTip: shortTip.isEmpty ? "已分析画面" : shortTip,
            direction: .none,
            tilt: .none,
            cameraAction: nil,
            bestCropBox: nil,
            focusPoint: nil,
            issues: condensed.count > 48 ? [String(condensed.prefix(120))] : [],
            latencyMs: latencyMs,
            timestamp: .now
        )
    }

    private static func extractStringField(_ key: String, from text: String) -> String? {
        let pattern = "\"\(key)\"\\s*:\\s*\"([^\"]{2,60})\""
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sanitizeAction(_ action: CameraActionSuggestion?) -> CameraActionSuggestion? {
        guard let action else { return nil }
        let zoom = action.zoomFactor.map { min(max($0, 0.5), 5.0) }
        let ev = action.evBias.map { min(max($0, -2.0), 2.0) }
        if zoom == nil && ev == nil { return nil }
        return CameraActionSuggestion(zoomFactor: zoom, evBias: ev)
    }

    private static func extractJSONObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            return nil
        }
        return String(text[start...end])
    }
}
