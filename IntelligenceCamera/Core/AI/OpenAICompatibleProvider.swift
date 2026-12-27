import Foundation

struct OpenAICompatibleProvider: AIProvider {
    let snapshot: AIProviderSnapshot

    func analyzeFrame(
        imageData: Data,
        referenceImageData: Data?,
        context: CameraContext,
        systemPrompt: String,
        userQuestion: String?
    ) async throws -> GuidanceResult {
        let fullSystem = AIPromptBuilder.buildLiveSystemPrompt(userPreset: systemPrompt)
        let userText = AIPromptBuilder.buildLiveUserPrompt(
            context: context,
            userQuestion: userQuestion,
            hasReferenceImage: referenceImageData != nil
        )
        var images: [Data] = []
        if let ref = referenceImageData {
            images.append(ref)
        }
        images.append(imageData)

        let (text, latencyMs) = try await sendVisionRequestWithRetry(
            systemPrompt: fullSystem,
            userText: userText,
            images: images,
            detail: "low",
            maxTokens: max(snapshot.maxTokens, 1024)
        )
        return GuidanceParser.parse(rawText: text, latencyMs: latencyMs)
    }

    func reviewPhoto(imageData: Data, systemPrompt: String) async throws -> GuidanceResult {
        let fullSystem = AIPromptBuilder.buildPostReviewSystemPrompt(userPreset: systemPrompt)
        let (text, latencyMs) = try await sendVisionRequestWithRetry(
            systemPrompt: fullSystem,
            userText: "请质检这张刚拍好的照片，给出评分、问题点和是否需要重拍的简短建议。",
            images: [imageData],
            detail: "auto",
            maxTokens: max(snapshot.maxTokens, 1536)
        )
        return GuidanceParser.parse(rawText: text, latencyMs: latencyMs)
    }

    func testConnection() async throws -> String {
        let tinyJPEG = AIPromptBuilder.makeTinyTestJPEG()
        let (text, latencyMs) = try await sendVisionRequestWithRetry(
            systemPrompt: "你是测试助手，请用不超过12个字回答用户看到的颜色。",
            userText: "请简短说明你在这张图里看到了什么颜色，以验证视觉能力正常。",
            images: [tinyJPEG],
            detail: "low",
            maxTokens: 512
        )
        return "连接成功（\(latencyMs) ms）：\(text.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    func resolveEndpointURL() throws -> URL {
        let raw = snapshot.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            throw AIProviderError.invalidURL(raw)
        }
        let normalized = raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        let endpointString: String
        if normalized.hasSuffix("/chat/completions") {
            endpointString = normalized
        } else {
            endpointString = "\(normalized)/chat/completions"
        }
        guard let url = URL(string: endpointString) else {
            throw AIProviderError.invalidURL(endpointString)
        }
        return url
    }

    /// Retries once with a larger token budget if a reasoning model exhausts max_tokens before emitting content.
    private func sendVisionRequestWithRetry(
        systemPrompt: String,
        userText: String,
        images: [Data],
        detail: String,
        maxTokens: Int
    ) async throws -> (String, Int) {
        let first = try await sendVisionRequest(
            systemPrompt: systemPrompt,
            userText: userText,
            images: images,
            detail: detail,
            maxTokens: maxTokens
        )
        if !first.text.isEmpty {
            return (first.text, first.latencyMs)
        }

        if first.finishReason == "length", maxTokens < 3072 {
            let expandedTokens = min(maxTokens * 2, 4096)
            let retry = try await sendVisionRequest(
                systemPrompt: systemPrompt,
                userText: userText,
                images: images,
                detail: detail,
                maxTokens: expandedTokens
            )
            if !retry.text.isEmpty {
                return (retry.text, retry.latencyMs)
            }
            if !retry.reasoningFallback.isEmpty {
                return (retry.reasoningFallback, retry.latencyMs)
            }
            throw AIProviderError.decodingFailed("模型思考耗尽了 Max Tokens（\(expandedTokens)），未输出正文，请在设置中调大 Max Tokens 或换更快的模型。")
        }

        if !first.reasoningFallback.isEmpty {
            return (first.reasoningFallback, first.latencyMs)
        }

        throw AIProviderError.emptyResponse
    }

    private func sendVisionRequest(
        systemPrompt: String,
        userText: String,
        images: [Data],
        detail: String,
        maxTokens: Int
    ) async throws -> (text: String, reasoningFallback: String, finishReason: String?, latencyMs: Int) {
        guard !snapshot.modelName.isEmpty else {
            throw AIProviderError.missingModel
        }

        let url = try resolveEndpointURL()

        var contentParts: [[String: Any]] = [
            [
                "type": "text",
                "text": userText
            ]
        ]

        for imgData in images {
            let base64 = imgData.base64EncodedString()
            contentParts.append([
                "type": "image_url",
                "image_url": [
                    "url": "data:image/jpeg;base64,\(base64)",
                    "detail": detail
                ]
            ])
        }

        let payload: [String: Any] = [
            "model": snapshot.modelName,
            "max_tokens": maxTokens,
            "temperature": 0.3,
            "messages": [
                [
                    "role": "system",
                    "content": systemPrompt
                ],
                [
                    "role": "user",
                    "content": contentParts
                ]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = max(snapshot.timeoutSeconds, 25)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !snapshot.apiKey.isEmpty {
            request.setValue("Bearer \(snapshot.apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIProviderError.emptyResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "未知错误"
            throw AIProviderError.httpError(statusCode: httpResponse.statusCode, message: body)
        }

        let decoded = try JSONDecoder().decode(OpenAIChatResponse.self, from: data)
        guard let choice = decoded.choices.first else {
            throw AIProviderError.emptyResponse
        }

        let content = (choice.message.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let reasoning = (choice.message.reasoningContent ?? choice.message.reasoning ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return (content, reasoning, choice.finishReason, latencyMs)
    }
}

private struct OpenAIChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: MessageContent?
            let reasoningContent: String?
            let reasoning: String?

            enum CodingKeys: String, CodingKey {
                case content
                case reasoningContent = "reasoning_content"
                case reasoning
            }

            var textContent: String? {
                switch content {
                case .string(let value):
                    return value
                case .parts(let parts):
                    return parts.compactMap(\.text).joined(separator: "\n")
                case .none:
                    return nil
                }
            }
        }

        struct ContentPart: Decodable {
            let type: String?
            let text: String?
        }

        enum MessageContent: Decodable {
            case string(String)
            case parts([ContentPart])

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if container.decodeNil() {
                    self = .string("")
                } else if let str = try? container.decode(String.self) {
                    self = .string(str)
                } else if let parts = try? container.decode([ContentPart].self) {
                    self = .parts(parts)
                } else {
                    self = .string("")
                }
            }
        }

        let message: Message
        let finishReason: String?

        enum CodingKeys: String, CodingKey {
            case message
            case finishReason = "finish_reason"
        }
    }

    let choices: [Choice]
}
