import Foundation

struct AnthropicProvider: AIProvider {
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

        let (text, latencyMs) = try await sendMessagesRequest(
            systemPrompt: fullSystem,
            userText: userText,
            images: images,
            maxTokens: max(snapshot.maxTokens, 1024)
        )
        return GuidanceParser.parse(rawText: text, latencyMs: latencyMs)
    }

    func reviewPhoto(imageData: Data, systemPrompt: String) async throws -> GuidanceResult {
        let fullSystem = AIPromptBuilder.buildPostReviewSystemPrompt(userPreset: systemPrompt)
        let (text, latencyMs) = try await sendMessagesRequest(
            systemPrompt: fullSystem,
            userText: "请质检这张刚拍好的照片，给出评分、问题点和是否需要重拍的简短建议。",
            images: [imageData],
            maxTokens: max(snapshot.maxTokens, 1536)
        )
        return GuidanceParser.parse(rawText: text, latencyMs: latencyMs)
    }

    func testConnection() async throws -> String {
        let tinyJPEG = AIPromptBuilder.makeTinyTestJPEG()
        let (text, latencyMs) = try await sendMessagesRequest(
            systemPrompt: "你是测试助手，请用不超过12个字回答用户看到的颜色。",
            userText: "请简短说明你在这张图里看到了什么颜色，以验证视觉能力正常。",
            images: [tinyJPEG],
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
        if normalized.hasSuffix("/v1/messages") || normalized.hasSuffix("/messages") {
            endpointString = normalized
        } else if normalized.hasSuffix("/v1") {
            endpointString = "\(normalized)/messages"
        } else {
            endpointString = "\(normalized)/v1/messages"
        }
        guard let url = URL(string: endpointString) else {
            throw AIProviderError.invalidURL(endpointString)
        }
        return url
    }

    private func sendMessagesRequest(
        systemPrompt: String,
        userText: String,
        images: [Data],
        maxTokens: Int
    ) async throws -> (String, Int) {
        guard !snapshot.modelName.isEmpty else {
            throw AIProviderError.missingModel
        }
        guard !snapshot.apiKey.isEmpty else {
            throw AIProviderError.missingAPIKey
        }

        let url = try resolveEndpointURL()

        var contentBlocks: [[String: Any]] = []
        for imgData in images {
            contentBlocks.append([
                "type": "image",
                "source": [
                    "type": "base64",
                    "media_type": "image/jpeg",
                    "data": imgData.base64EncodedString()
                ]
            ])
        }
        contentBlocks.append([
            "type": "text",
            "text": userText
        ])

        let payload: [String: Any] = [
            "model": snapshot.modelName,
            "max_tokens": maxTokens,
            "temperature": 0.3,
            "system": systemPrompt,
            "messages": [
                [
                    "role": "user",
                    "content": contentBlocks
                ]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = max(snapshot.timeoutSeconds, 25)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(snapshot.apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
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

        let decoded = try JSONDecoder().decode(AnthropicMessageResponse.self, from: data)
        let text = decoded.content
            .filter { $0.type == "text" }
            .compactMap(\.text)
            .joined(separator: "\n")

        guard !text.isEmpty else {
            throw AIProviderError.emptyResponse
        }

        return (text, latencyMs)
    }
}

private struct AnthropicMessageResponse: Decodable {
    struct Block: Decodable {
        let type: String
        let text: String?
    }

    let content: [Block]
}
