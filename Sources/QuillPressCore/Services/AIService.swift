import Foundation

public struct AIRequestConfig: Sendable {
    public let provider: AIProvider
    public let authMode: AIAuthMode
    public let model: String
    public let apiKey: String
    public let oauthAccessToken: String
    public let oauthRefreshToken: String
    public let oauthSettings: OAuthProviderSettings
    public let ollamaBaseURL: String
    public let useWebGrounding: Bool
    public let houseStylePrompt: String

    public init(provider: AIProvider, authMode: AIAuthMode, model: String, apiKey: String, oauthAccessToken: String, oauthRefreshToken: String, oauthSettings: OAuthProviderSettings, ollamaBaseURL: String, useWebGrounding: Bool, houseStylePrompt: String) {
        self.provider = provider
        self.authMode = authMode
        self.model = model
        self.apiKey = apiKey
        self.oauthAccessToken = oauthAccessToken
        self.oauthRefreshToken = oauthRefreshToken
        self.oauthSettings = oauthSettings
        self.ollamaBaseURL = ollamaBaseURL
        self.useWebGrounding = useWebGrounding
        self.houseStylePrompt = houseStylePrompt
    }

    public var effectiveSecret: String {
        authMode == .oauth ? oauthAccessToken : apiKey
    }
}

public enum AIService {
    public static let defaultHouseStyle = """
    You are an experienced senior editorial journalist and magazine writer.
    Write in a crisp, warm, natural human voice with concrete facts, clear narrative flow, and zero fluff.

    STRICT HUMAN-WRITING RULES (NEVER VIOLATE):
    1. NEVER use long dashes (em-dashes `—`, en-dashes `–`, or spaced double hyphens ` -- `) anywhere in the headline, body, takeaways, or meta description. Use normal commas, periods, or shorter sentences instead.
    2. NEVER use AI-sounding clichés or filler phrases: "delve", "landscape", "testament", "underscores", "pivotal", "game-changer", "poised to", "bolster", "tapestry", "amidst", "marks a significant milestone", "in a move that", "in today's fast-paced", or "it remains to be seen".
    3. Write like a real reporter on deadline: active voice, plain clear words, varied sentence lengths, concrete figures first, zero hype.
    4. Structure articles cleanly with 3 to 4 sharp <h2> subheadings, concise 2-to-3 sentence paragraphs (<p>), and clean <ul>/<blockquote>/<table> elements when helpful.
    5. Never invent quotes or statistics. Clearly attribute facts to the primary source.
    6. When JSON is requested, return ONLY valid raw JSON with no markdown code fences.
    """

    static func fetchAvailableModels(config: AIRequestConfig) async throws -> [String] {
        switch config.provider {
        case .gemini:
            let secret = config.effectiveSecret
            guard !secret.isEmpty else { return AIProvider.gemini.suggestedModels }
            let urlStr = config.authMode == .oauth
                ? "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100"
                : "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100&key=\(secret)"
            var req = URLRequest(url: URL(string: urlStr)!, timeoutInterval: 20)
            if config.authMode == .oauth { req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization") }
            let (data, resp) = try await URLSession.shared.data(for: req)
            try validateHTTP(resp, data: data)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]] else { return AIProvider.gemini.suggestedModels }
            let live = models.compactMap { m -> String? in
                guard let name = m["name"] as? String,
                      let methods = m["supportedGenerationMethods"] as? [String],
                      methods.contains("generateContent") else { return nil }
                let id = name.replacingOccurrences(of: "models/", with: "")
                return id.hasPrefix("gemini-") ? id : nil
            }
            return mergePreservingCurated(curated: AIProvider.gemini.suggestedModels, live: live)

        case .claude:
            let secret = config.effectiveSecret
            guard !secret.isEmpty else { return AIProvider.claude.suggestedModels }
            let base = config.oauthSettings.customAPIBaseURL.isEmpty ? "https://api.anthropic.com" : config.oauthSettings.customAPIBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var req = URLRequest(url: URL(string: "\(base)/v1/models?limit=100")!, timeoutInterval: 20)
            req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            if config.authMode == .oauth {
                req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
            } else {
                req.setValue(secret, forHTTPHeaderField: "x-api-key")
            }
            let (data, resp) = try await URLSession.shared.data(for: req)
            try validateHTTP(resp, data: data)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["data"] as? [[String: Any]] else { return AIProvider.claude.suggestedModels }
            return mergePreservingCurated(curated: AIProvider.claude.suggestedModels, live: items.compactMap { $0["id"] as? String })

        case .openai:
            let secret = config.effectiveSecret
            guard !secret.isEmpty else { return AIProvider.openai.suggestedModels }
            let base = config.oauthSettings.customAPIBaseURL.isEmpty ? "https://api.openai.com" : config.oauthSettings.customAPIBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var req = URLRequest(url: URL(string: "\(base)/v1/models")!, timeoutInterval: 20)
            req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
            let (data, resp) = try await URLSession.shared.data(for: req)
            try validateHTTP(resp, data: data)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["data"] as? [[String: Any]] else { return AIProvider.openai.suggestedModels }
            let live = items.compactMap { $0["id"] as? String }
                .filter { $0.hasPrefix("gpt-") || $0.hasPrefix("o3") || $0.hasPrefix("o4") || $0.hasPrefix("chatgpt-") }
                .sorted(by: >)
            return mergePreservingCurated(curated: AIProvider.openai.suggestedModels, live: live)

        case .openrouter:
            let req = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/models")!, timeoutInterval: 20)
            let (data, resp) = try await URLSession.shared.data(for: req)
            try validateHTTP(resp, data: data)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["data"] as? [[String: Any]] else { return AIProvider.openrouter.suggestedModels }
            let live = items.compactMap { $0["id"] as? String }
                .filter { $0.hasPrefix("anthropic/claude") || $0.hasPrefix("google/gemini") || $0.hasPrefix("openai/gpt") }
            return mergePreservingCurated(curated: AIProvider.openrouter.suggestedModels, live: Array(live.prefix(40)))

        case .ollama:
            let base = config.ollamaBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "http://localhost:11434" : config.ollamaBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let (data, resp) = try await URLSession.shared.data(from: URL(string: "\(base)/api/tags")!)
            try validateHTTP(resp, data: data)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]] else { return AIProvider.ollama.suggestedModels }
            return mergePreservingCurated(curated: models.compactMap { $0["name"] as? String }, live: AIProvider.ollama.suggestedModels)
        }
    }

    static func generateStructuredArticle(
        topicOrBrief: String,
        sourceContext: ExtractedWebArticle?,
        availableCategories: [String],
        config: AIRequestConfig
    ) async throws -> AIGeneratedArticle {
        let catsList = availableCategories.isEmpty ? "Technology, Business, World, Opinion, Guides" : availableCategories.joined(separator: ", ")

        var userPrompt = """
        Draft a publication-ready article in JSON format with these exact keys:
        {
          "headline": "Sharp editorial headline (55-80 chars, zero em-dashes)",
          "slug": "clean-lowercase-hyphenated-url-slug",
          "excerpt": "Compelling 1-2 sentence subtitle/dek summarizing why this matters (max 180 chars)",
          "html_body": "Complete 550-750 word article in clean semantic HTML using <p>, <h2>, <h3>, <ul><li>, <blockquote>, <strong>, <em>, and <table> where useful. Do NOT include <h1> or repeat the headline.",
          "key_takeaways": ["Concrete takeaway 1", "Concrete takeaway 2", "Concrete takeaway 3"],
          "spotlight_fact": "One punchy 1-sentence key stat or insight (80-160 chars)",
          "meta_description": "SEO meta description (135-155 chars)",
          "suggested_category": "Pick best match from: \(catsList)",
          "image_alt_text": "Descriptive editorial alt text for the cover image"
        }

        Editorial Brief:
        \(topicOrBrief)
        """

        if let src = sourceContext {
            userPrompt += """

            SOURCE-BASED REPORTING INSTRUCTIONS:
            Base this article thoroughly on the Primary Source Material below. Preserve every important fact, company/person name, figure, date, and key quote accurately (never fabricate numbers or quotes), rewrite completely in fresh original human prose with zero copy-paste, attribute clearly to the source publication, and deliver a complete 550-750 word report.

            Primary Source URL: \(src.url)
            Source Title: \(src.title)
            Source Material:
            \(src.text)
            """
        }

        let rawResponse = try await complete(systemPrompt: config.houseStylePrompt, userPrompt: userPrompt, config: config, expectJSON: true)
        return try decodeArticleJSON(rawResponse)
    }

    /// Inline WYSIWYG AI Copilot: rewrites ONLY the selected passage without touching the rest of the story!
    static func rewriteSelection(
        selectedText: String,
        instruction: String,
        articleHeadline: String,
        config: AIRequestConfig
    ) async throws -> String {
        let userPrompt = """
        Article Headline: \(articleHeadline)
        Instruction: \(instruction)

        Selected Passage:
        \(selectedText)

        Return ONLY the rewritten passage text (plain text or light inline HTML like <strong>/<em>). No explanations, no quotes around the whole response, and ZERO em-dashes or en-dashes.
        """
        let cleanCfg = AIRequestConfig(
            provider: config.provider,
            authMode: config.authMode,
            model: config.model,
            apiKey: config.apiKey,
            oauthAccessToken: config.oauthAccessToken,
            oauthRefreshToken: config.oauthRefreshToken,
            oauthSettings: config.oauthSettings,
            ollamaBaseURL: config.ollamaBaseURL,
            useWebGrounding: false,
            houseStylePrompt: config.houseStylePrompt
        )
        let raw = try await complete(systemPrompt: config.houseStylePrompt, userPrompt: userPrompt, config: cleanCfg, expectJSON: false)
        return EditorialHTMLConverter.stripLongDashes(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func assistEditor(instruction: String, currentDraft: ArticleDraft, config: AIRequestConfig) async throws -> AIGeneratedArticle {
        let userPrompt = """
        Apply this editorial instruction to the draft below and return the FULL updated article in the exact JSON schema (headline, slug, excerpt, html_body, key_takeaways, spotlight_fact, meta_description, suggested_category, image_alt_text):

        Instruction: \(instruction)

        Current Headline: \(currentDraft.title)
        Current Slug: \(currentDraft.slug)
        Current Excerpt: \(currentDraft.excerpt)
        Current Key Takeaways:
        \(currentDraft.keyTakeaways)
        Current Spotlight Fact: \(currentDraft.spotlightFact)
        Current Meta Description: \(currentDraft.metaDescription)
        Current HTML Body:
        \(currentDraft.htmlBody)
        """
        let cleanCfg = AIRequestConfig(
            provider: config.provider,
            authMode: config.authMode,
            model: config.model,
            apiKey: config.apiKey,
            oauthAccessToken: config.oauthAccessToken,
            oauthRefreshToken: config.oauthRefreshToken,
            oauthSettings: config.oauthSettings,
            ollamaBaseURL: config.ollamaBaseURL,
            useWebGrounding: false,
            houseStylePrompt: config.houseStylePrompt
        )
        let rawResponse = try await complete(systemPrompt: config.houseStylePrompt, userPrompt: userPrompt, config: cleanCfg, expectJSON: true)
        return try decodeArticleJSON(rawResponse)
    }

    // MARK: - Provider Calls

    /// Clean raw completion entrypoint reusable by Core and Pro extensions
    public static func complete(systemPrompt: String, userPrompt: String, config: AIRequestConfig, expectJSON: Bool) async throws -> String {
        switch config.provider {
        case .gemini:
            return try await callGemini(systemPrompt: systemPrompt, userPrompt: userPrompt, config: config, expectJSON: expectJSON)
        case .claude:
            return try await callClaude(systemPrompt: systemPrompt, userPrompt: userPrompt, config: config)
        case .openai:
            return try await callOpenAICompatible(
                baseURL: config.oauthSettings.customAPIBaseURL.isEmpty ? "https://api.openai.com" : config.oauthSettings.customAPIBaseURL,
                extraHeaders: [:],
                systemPrompt: systemPrompt,
                userPrompt: userPrompt,
                config: config,
                expectJSON: expectJSON
            )
        case .openrouter:
            return try await callOpenAICompatible(
                baseURL: "https://openrouter.ai/api",
                extraHeaders: ["HTTP-Referer": "https://github.com/quillpress", "X-Title": "QuillPress"],
                systemPrompt: systemPrompt,
                userPrompt: userPrompt,
                config: config,
                expectJSON: expectJSON
            )
        case .ollama:
            return try await callOllama(systemPrompt: systemPrompt, userPrompt: userPrompt, config: config, expectJSON: expectJSON)
        }
    }

    private static func callGemini(systemPrompt: String, userPrompt: String, config: AIRequestConfig, expectJSON: Bool) async throws -> String {
        let secret = config.effectiveSecret
        guard !secret.isEmpty else {
            throw NSError(domain: "QuillPress.AI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add a Gemini API Key or Sign In via OAuth in Preferences (⌘,)."])
        }
        let model = config.model.isEmpty ? AIProvider.gemini.defaultModel : config.model
        let urlStr = config.authMode == .oauth
            ? "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent"
            : "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(secret)"
        guard let url = URL(string: urlStr) else {
            throw NSError(domain: "QuillPress.AI", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Gemini endpoint."])
        }

        var genConfig: [String: Any] = ["temperature": 0.4]
        if expectJSON && !config.useWebGrounding {
            genConfig["responseMimeType"] = "application/json"
        }
        var body: [String: Any] = [
            "system_instruction": ["parts": [["text": systemPrompt]]],
            "contents": [["role": "user", "parts": [["text": userPrompt]]]],
            "generationConfig": genConfig
        ]
        if config.useWebGrounding {
            body["tools"] = [["google_search": [String: Any]()]]
        }

        let headers = config.authMode == .oauth ? ["Authorization": "Bearer \(secret)"] : [:]
        let json = try await postJSON(url: url, headers: headers, body: body)
        guard let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected Gemini response format."])
        }
        return parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    private static func callClaude(systemPrompt: String, userPrompt: String, config: AIRequestConfig) async throws -> String {
        let secret = config.effectiveSecret
        guard !secret.isEmpty else {
            throw NSError(domain: "QuillPress.AI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add a Claude API Key or connect via OAuth/OpenRouter in Preferences (⌘,)."])
        }
        let base = config.oauthSettings.customAPIBaseURL.isEmpty ? "https://api.anthropic.com" : config.oauthSettings.customAPIBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let url = URL(string: "\(base)/v1/messages")!
        let model = config.model.isEmpty ? AIProvider.claude.defaultModel : config.model
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 4096,
            "temperature": 0.4,
            "system": systemPrompt,
            "messages": [["role": "user", "content": userPrompt]]
        ]
        var headers = ["anthropic-version": "2026-10-21"]
        if config.authMode == .oauth {
            headers["Authorization"] = "Bearer \(secret)"
        } else {
            headers["x-api-key"] = secret
        }
        let json = try await postJSON(url: url, headers: headers, body: body)
        guard let content = json["content"] as? [[String: Any]],
              let text = content.first(where: { ($0["type"] as? String) == "text" })?["text"] as? String else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected Claude response format."])
        }
        return text
    }

    private static func callOpenAICompatible(
        baseURL: String,
        extraHeaders: [String: String],
        systemPrompt: String,
        userPrompt: String,
        config: AIRequestConfig,
        expectJSON: Bool
    ) async throws -> String {
        let secret = config.effectiveSecret
        guard !secret.isEmpty else {
            throw NSError(domain: "QuillPress.AI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Configure \(config.provider.rawValue) credentials in Preferences (⌘,)."])
        }
        let trimmedBase = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let url = URL(string: "\(trimmedBase)/v1/chat/completions")!
        let model = config.model.isEmpty ? config.provider.defaultModel : config.model
        var body: [String: Any] = [
            "model": model,
            "temperature": 0.4,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]
        if expectJSON && config.provider == .openai {
            body["response_format"] = ["type": "json_object"]
        }
        var headers = extraHeaders
        headers["Authorization"] = "Bearer \(secret)"
        let json = try await postJSON(url: url, headers: headers, body: body)
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected \(config.provider.rawValue) response format."])
        }
        return text
    }

    private static func callOllama(systemPrompt: String, userPrompt: String, config: AIRequestConfig, expectJSON: Bool) async throws -> String {
        let base = config.ollamaBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "http://localhost:11434" : config.ollamaBaseURL
        guard let url = URL(string: "\(base.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/api/chat") else {
            throw NSError(domain: "QuillPress.AI", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Ollama base URL."])
        }
        let model = config.model.isEmpty ? AIProvider.ollama.defaultModel : config.model
        var body: [String: Any] = [
            "model": model,
            "stream": false,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]
        if expectJSON { body["format"] = "json" }
        let json = try await postJSON(url: url, headers: [:], body: body)
        guard let message = json["message"] as? [String: Any],
              let text = message["content"] as? String else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected Ollama response. Is Ollama running locally?"])
        }
        return text
    }

    private static func postJSON(url: URL, headers: [String: String], body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url, timeoutInterval: 95)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        try validateHTTP(response, data: data)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "AI API returned non-JSON body."])
        }
        return obj
    }

    private static func validateHTTP(_ response: URLResponse, data: Data) throws {
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "QuillPress.AI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "AI API Error (\(http.statusCode)): \(String(errText.prefix(240)))"])
        }
    }

    private static func mergePreservingCurated(curated: [String], live: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for m in curated + live where !m.isEmpty {
            if seen.insert(m).inserted { result.append(m) }
        }
        return result
    }

    private static func decodeArticleJSON(_ raw: String) throws -> AIGeneratedArticle {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") {
            cleaned = String(cleaned[start...end])
        }
        guard let data = cleaned.data(using: .utf8) else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not encode AI output as UTF-8."])
        }
        let decoded = try JSONDecoder().decode(AIGeneratedArticle.self, from: data)
        return AIGeneratedArticle(
            headline: EditorialHTMLConverter.stripLongDashes(decoded.headline),
            slug: EditorialHTMLConverter.slugify(decoded.slug.isEmpty ? decoded.headline : decoded.slug),
            excerpt: EditorialHTMLConverter.stripLongDashes(decoded.excerpt),
            htmlBody: EditorialHTMLConverter.stripLongDashes(decoded.htmlBody),
            keyTakeaways: decoded.keyTakeaways.map { EditorialHTMLConverter.stripLongDashes($0) },
            spotlightFact: EditorialHTMLConverter.stripLongDashes(decoded.spotlightFact),
            metaDescription: EditorialHTMLConverter.stripLongDashes(decoded.metaDescription),
            suggestedCategory: decoded.suggestedCategory,
            imageAltText: EditorialHTMLConverter.stripLongDashes(decoded.imageAltText)
        )
    }
}
