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
        (authMode == .oauth ? oauthAccessToken : apiKey).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func withUpdatedOAuthTokens(accessToken: String, refreshToken: String?) -> AIRequestConfig {
        AIRequestConfig(
            provider: provider,
            authMode: authMode,
            model: model,
            apiKey: apiKey,
            oauthAccessToken: accessToken,
            oauthRefreshToken: refreshToken ?? oauthRefreshToken,
            oauthSettings: oauthSettings,
            ollamaBaseURL: ollamaBaseURL,
            useWebGrounding: useWebGrounding,
            houseStylePrompt: houseStylePrompt
        )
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

    private static func normalizedBaseURL(_ raw: String, defaultValue: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { trimmed = defaultValue }
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            let scheme = defaultValue.lowercased().hasPrefix("http://") ? "http://" : "https://"
            trimmed = "\(scheme)\(trimmed)"
        }
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        return trimmed
    }

    private static func buildURL(_ base: String, path: String, queryItems: [URLQueryItem] = [], errorMessage: String) throws -> URL {
        guard var comps = URLComponents(string: "\(base)\(path)") else {
            throw NSError(domain: "QuillPress.AI", code: 400, userInfo: [NSLocalizedDescriptionKey: errorMessage])
        }
        if !queryItems.isEmpty {
            comps.queryItems = (comps.queryItems ?? []) + queryItems
        }
        guard let url = comps.url else {
            throw NSError(domain: "QuillPress.AI", code: 400, userInfo: [NSLocalizedDescriptionKey: errorMessage])
        }
        return url
    }

    /// Automatically refreshes expired OAuth access tokens (e.g. 1-hour Google Gemini OAuth tokens) on HTTP 401 and persists the new token in Keychain.
    private static func withOAuthRefreshIfNeeded<T>(
        config: AIRequestConfig,
        operation: (AIRequestConfig) async throws -> T
    ) async throws -> T {
        do {
            return try await operation(config)
        } catch let err as NSError where err.code == 401
            && config.authMode == .oauth
            && !config.oauthRefreshToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && config.provider != .ollama
            && config.provider != .openrouter {
            let refreshed = try await OAuthService.refreshAccessToken(
                provider: config.provider,
                refreshToken: config.oauthRefreshToken,
                settings: config.oauthSettings
            )
            try KeychainHelper.requireSave(refreshed.accessToken, account: config.provider.oauthAccessTokenAccount)
            if let newRefresh = refreshed.refreshToken, !newRefresh.isEmpty {
                try KeychainHelper.requireSave(newRefresh, account: config.provider.oauthRefreshTokenAccount)
            }
            let updatedConfig = config.withUpdatedOAuthTokens(
                accessToken: refreshed.accessToken,
                refreshToken: refreshed.refreshToken
            )
            return try await operation(updatedConfig)
        }
    }

    static func fetchAvailableModels(config: AIRequestConfig) async throws -> [String] {
        try await withOAuthRefreshIfNeeded(config: config) { activeConfig in
            switch activeConfig.provider {
            case .gemini:
                let secret = activeConfig.effectiveSecret
                guard !secret.isEmpty else { return AIProvider.gemini.suggestedModels }
                var query = [URLQueryItem(name: "pageSize", value: "100")]
                if activeConfig.authMode != .oauth {
                    query.append(URLQueryItem(name: "key", value: secret))
                }
                let url = try buildURL(
                    "https://generativelanguage.googleapis.com",
                    path: "/v1beta/models",
                    queryItems: query,
                    errorMessage: "Invalid Gemini models endpoint URL."
                )
                var req = URLRequest(url: url, timeoutInterval: 20)
                if activeConfig.authMode == .oauth { req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization") }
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
                let secret = activeConfig.effectiveSecret
                guard !secret.isEmpty else { return AIProvider.claude.suggestedModels }
                let base = normalizedBaseURL(activeConfig.oauthSettings.customAPIBaseURL, defaultValue: "https://api.anthropic.com")
                let url = try buildURL(
                    base,
                    path: "/v1/models",
                    queryItems: [URLQueryItem(name: "limit", value: "100")],
                    errorMessage: "Invalid Anthropic API Base URL."
                )
                var req = URLRequest(url: url, timeoutInterval: 20)
                req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
                if activeConfig.authMode == .oauth {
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
                let secret = activeConfig.effectiveSecret
                guard !secret.isEmpty else { return AIProvider.openai.suggestedModels }
                let base = normalizedBaseURL(activeConfig.oauthSettings.customAPIBaseURL, defaultValue: "https://api.openai.com")
                let url = try buildURL(base, path: "/v1/models", errorMessage: "Invalid OpenAI API Base URL.")
                var req = URLRequest(url: url, timeoutInterval: 20)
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
                let url = try buildURL("https://openrouter.ai/api", path: "/v1/models", errorMessage: "Invalid OpenRouter models URL.")
                let req = URLRequest(url: url, timeoutInterval: 20)
                let (data, resp) = try await URLSession.shared.data(for: req)
                try validateHTTP(resp, data: data)
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let items = json["data"] as? [[String: Any]] else { return AIProvider.openrouter.suggestedModels }
                let live = items.compactMap { $0["id"] as? String }
                    .filter { $0.hasPrefix("anthropic/claude") || $0.hasPrefix("google/gemini") || $0.hasPrefix("openai/gpt") }
                return mergePreservingCurated(curated: AIProvider.openrouter.suggestedModels, live: Array(live.prefix(40)))

            case .ollama:
                let base = normalizedBaseURL(activeConfig.ollamaBaseURL, defaultValue: "http://localhost:11434")
                let url = try buildURL(base, path: "/api/tags", errorMessage: "Invalid Ollama base URL. Check Preferences → AI & OAuth.")
                let (data, resp) = try await URLSession.shared.data(from: url)
                try validateHTTP(resp, data: data)
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let models = json["models"] as? [[String: Any]] else { return AIProvider.ollama.suggestedModels }
                return mergePreservingCurated(curated: models.compactMap { $0["name"] as? String }, live: AIProvider.ollama.suggestedModels)
            }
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
          "html_body": "Complete 550-750 word article in clean semantic HTML using <p>, <h2>, <h3>, <ul><li>, <blockquote>, <strong>, <em>, and <table> where useful. Do NOT include <h1>, do NOT repeat the headline, and do NOT append a Summary section inside html_body (put the 55-60 word summary in inshorts_summary instead).",
          "key_takeaways": ["Concrete takeaway 1", "Concrete takeaway 2", "Concrete takeaway 3"],
          "spotlight_fact": "One punchy 1-sentence key stat or insight (80-160 chars)",
          "meta_description": "SEO meta description (135-155 chars)",
          "suggested_category": "Pick best match from: \(catsList)",
          "image_alt_text": "Descriptive editorial alt text for the cover image",
          "inshorts_summary": "Single concise 55-60 word paragraph summarizing the article's core news, key numbers, and main takeaway for Inshorts syndication. Strictly 55 to 60 words, one single plain-text paragraph, zero em-dashes or en-dashes, no 'Summary:' prefix."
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

    static func assistEditor(instruction: String, currentDraft: ArticleDraft, config: AIRequestConfig) async throws -> AIGeneratedArticle {
        let userPrompt = """
        Apply this editorial instruction to the draft below and return the FULL updated article in the exact JSON schema (headline, slug, excerpt, html_body, key_takeaways, spotlight_fact, meta_description, suggested_category, image_alt_text, inshorts_summary):
        Note: Keep `inshorts_summary` as a single concise 55-60 word paragraph summarizing the core news, key numbers, and takeaway (zero em-dashes, no 'Summary:' prefix), and do NOT embed a Summary section inside `html_body`.

        Instruction: \(instruction)

        Current Headline: \(currentDraft.title)
        Current Slug: \(currentDraft.slug)
        Current Excerpt: \(currentDraft.excerpt)
        Current Key Takeaways:
        \(currentDraft.keyTakeaways)
        Current Spotlight Fact: \(currentDraft.spotlightFact)
        Current Meta Description: \(currentDraft.metaDescription)
        Current 60-Word Inshorts Summary: \(currentDraft.endSummary)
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
        let input = UsageMeter.tokens(systemPrompt + userPrompt)
        try await UsageMeter.shared.charge(input, enforce: true)
        let result = try await withOAuthRefreshIfNeeded(config: config) { activeConfig in
            switch activeConfig.provider {
            case .gemini:
                return try await callGemini(systemPrompt: systemPrompt, userPrompt: userPrompt, config: activeConfig, expectJSON: expectJSON)
            case .claude:
                return try await callClaude(systemPrompt: systemPrompt, userPrompt: userPrompt, config: activeConfig)
            case .openai:
                return try await callOpenAICompatible(
                    baseURL: normalizedBaseURL(activeConfig.oauthSettings.customAPIBaseURL, defaultValue: "https://api.openai.com"),
                    extraHeaders: [:],
                    systemPrompt: systemPrompt,
                    userPrompt: userPrompt,
                    config: activeConfig,
                    expectJSON: expectJSON
                )
            case .openrouter:
                return try await callOpenAICompatible(
                    baseURL: "https://openrouter.ai/api",
                    extraHeaders: ["HTTP-Referer": "https://github.com/arunpd/quillpress", "X-Title": "QuillPress"],
                    systemPrompt: systemPrompt,
                    userPrompt: userPrompt,
                    config: activeConfig,
                    expectJSON: expectJSON
                )
            case .ollama:
                return try await callOllama(systemPrompt: systemPrompt, userPrompt: userPrompt, config: activeConfig, expectJSON: expectJSON)
            }
        }
        try await UsageMeter.shared.charge(UsageMeter.tokens(result), enforce: false)
        return result
    }

    private static func callGemini(systemPrompt: String, userPrompt: String, config: AIRequestConfig, expectJSON: Bool) async throws -> String {
        let secret = config.effectiveSecret
        guard !secret.isEmpty else {
            throw NSError(domain: "QuillPress.AI", code: 401, userInfo: [NSLocalizedDescriptionKey: "Add a Gemini API Key or Sign In via OAuth in Preferences (⌘,)."])
        }
        let rawModel = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = rawModel.isEmpty ? AIProvider.gemini.defaultModel : rawModel
        let encodedModel = model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
        let query = config.authMode == .oauth ? [] : [URLQueryItem(name: "key", value: secret)]
        let url = try buildURL(
            "https://generativelanguage.googleapis.com",
            path: "/v1beta/models/\(encodedModel):generateContent",
            queryItems: query,
            errorMessage: "Invalid Gemini endpoint or model name."
        )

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
        let base = normalizedBaseURL(config.oauthSettings.customAPIBaseURL, defaultValue: "https://api.anthropic.com")
        let url = try buildURL(base, path: "/v1/messages", errorMessage: "Invalid Anthropic API Base URL.")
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
        let trimmedBase = normalizedBaseURL(baseURL, defaultValue: "https://api.openai.com")
        let url = try buildURL(trimmedBase, path: "/v1/chat/completions", errorMessage: "Invalid \(config.provider.rawValue) API Base URL.")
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
        let base = normalizedBaseURL(config.ollamaBaseURL, defaultValue: "http://localhost:11434")
        let url = try buildURL(base, path: "/api/chat", errorMessage: "Invalid Ollama base URL.")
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

    /// Safely extracts the first balanced JSON object from raw AI output (handles markdown fences, leading prose, or inverted braces without trapping)
    static func extractBalancedJSONObject(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // If a ```json ... ``` or ``` ... ``` fenced block is present, prefer its inner contents
        if let regex = try? NSRegularExpression(pattern: #"```(?:json)?\s*([\s\S]*?)```"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let r = Range(match.range(at: 1), in: text) {
            let fenced = String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
            if fenced.contains("{") {
                text = fenced
            }
        }

        // Scan for balanced top-level `{ ... }` objects respecting JSON string escapes
        var idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "{" {
                var depth = 0
                var inString = false
                var escaped = false
                var cur = idx
                while cur < text.endIndex {
                    let ch = text[cur]
                    if inString {
                        if escaped {
                            escaped = false
                        } else if ch == "\\" {
                            escaped = true
                        } else if ch == "\"" {
                            inString = false
                        }
                    } else {
                        if ch == "\"" {
                            inString = true
                        } else if ch == "{" {
                            depth += 1
                        } else if ch == "}" {
                            depth -= 1
                            if depth == 0 {
                                let candidate = String(text[idx...cur])
                                if let data = candidate.data(using: .utf8),
                                   (try? JSONSerialization.jsonObject(with: data)) is [String: Any] {
                                    return candidate
                                }
                                break
                            }
                        }
                    }
                    cur = text.index(after: cur)
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    static func decodeArticleJSON(_ raw: String) throws -> AIGeneratedArticle {
        guard let jsonStr = extractBalancedJSONObject(from: raw),
              let data = jsonStr.data(using: .utf8) else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "AI response did not contain a valid JSON article object. Try running again."])
        }
        let decoded = try JSONDecoder().decode(AIGeneratedArticle.self, from: data)
        let extracted = EditorialHTMLConverter.extractEndSummary(from: decoded.htmlBody)
        let resolvedSummary = EditorialHTMLConverter.sanitizeEndSummary(
            decoded.endSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (extracted.summaryText ?? "")
                : decoded.endSummary
        )
        return AIGeneratedArticle(
            headline: decoded.headline,
            slug: EditorialHTMLConverter.slugify(decoded.slug.isEmpty ? decoded.headline : decoded.slug),
            excerpt: decoded.excerpt,
            htmlBody: extracted.bodyHTML,
            keyTakeaways: decoded.keyTakeaways.map { $0 },
            spotlightFact: decoded.spotlightFact,
            metaDescription: decoded.metaDescription,
            suggestedCategory: decoded.suggestedCategory,
            imageAltText: decoded.imageAltText,
            endSummary: resolvedSummary
        )
    }

    // MARK: - Inshorts-Compatible 55–60 Word End-of-Article Summary Generator (Available in Core & Pro)

    public static func generateInshortsSummary(title: String, htmlBody: String, config: AIRequestConfig) async throws -> String {
        let plain = String(EditorialHTMLConverter.stripHTML(htmlBody).prefix(9000))
        let prompt = """
        Write an Inshorts-compatible end-of-article summary for the story below.

        STRICT RULES:
        1. Write ONE single, self-contained paragraph of strictly 55 to 60 words. Count your words carefully before returning.
        2. Capture the core news, key numbers/facts, and main takeaway in crisp, natural human journalism prose.
        3. NEVER use em-dashes (—), en-dashes (–), bullet points, line breaks, or a leading "Summary:" label.
        4. Return ONLY raw JSON with this exact schema:
        {
          "inshorts_summary": "Your single 55-60 word paragraph here."
        }

        Headline: \(title)
        Article Text:
        \(plain)
        """
        let raw = try await complete(
            systemPrompt: "You are a sharp newsroom copy editor writing 55-60 word Inshorts news summaries. Return ONLY valid raw JSON with zero markdown fences and zero em-dashes.",
            userPrompt: prompt,
            config: config,
            expectJSON: true
        )
        struct InshortsPayload: Decodable {
            let inshorts_summary: String?
            let summary: String?
        }
        guard let jsonStr = extractBalancedJSONObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(InshortsPayload.self, from: data) else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not parse 60-word summary response. Try again."])
        }
        let cleaned = EditorialHTMLConverter.sanitizeEndSummary(decoded.inshorts_summary ?? decoded.summary ?? "")
        guard !cleaned.isEmpty else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "AI returned an empty summary. Try again."])
        }
        return cleaned
    }

    // MARK: - AI Short Summary / TL;DR Generator (For In-Editor Summary Box)

    public static func generateShortSummary(title: String, htmlBody: String, config: AIRequestConfig) async throws -> (summary: String, bullets: [String]) {
        let plain = String(EditorialHTMLConverter.stripHTML(htmlBody).prefix(9000))
        let prompt = """
        Summarize the following article into a crisp editorial TL;DR box for busy readers.
        NEVER use em-dashes or en-dashes. Use concrete facts only.
        Return ONLY raw JSON with this exact schema:
        {
          "summary": "2 crisp, factual sentences summarizing the core takeaway (max 45 words)",
          "bullets": ["Sharp factual bullet 1", "Sharp factual bullet 2", "Sharp factual bullet 3"]
        }

        Headline: \(title)
        Article Text:
        \(plain)
        """
        let raw = try await complete(
            systemPrompt: "You are a sharp newsroom copy editor. Return ONLY valid raw JSON with zero markdown fences and zero em-dashes.",
            userPrompt: prompt,
            config: config,
            expectJSON: true
        )
        struct SummaryPayload: Decodable {
            let summary: String
            let bullets: [String]
        }
        guard let jsonStr = extractBalancedJSONObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SummaryPayload.self, from: data) else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not parse AI summary response. Try again."])
        }
        return (
            summary: decoded.summary,
            bullets: decoded.bullets.map { $0 }.filter { !$0.isEmpty }
        )
    }

    // MARK: - AI Unique Editorial Cover Image Generator (Tier 3 Waterfall Fallback)

    public static func generateEditorialCoverImage(
        headline: String,
        excerpt: String,
        altHint: String,
        preferredProvider: AIProvider
    ) async throws -> (data: Data, providerLabel: String) {
        let subject = [headline, excerpt, altHint]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ". ")

        let artPrompt = """
        Create a clean, high-resolution, publication-grade 16:9 widescreen editorial cover photograph or modern magazine illustration for a digital news article.
        Topic: \(String(subject.prefix(500)))
        Art direction: Crisp editorial lighting, rich color depth, uncluttered focal composition suitable for a tech/business newsroom header.
        STRICT RULES: Absolutely NO text, NO letters, NO logos, NO watermarks, and NO borders anywhere in the image.
        """

        let geminiKey = KeychainHelper.read(account: AIProvider.gemini.apiKeyKeychainAccount).trimmingCharacters(in: .whitespacesAndNewlines)
        let openaiKey = KeychainHelper.read(account: AIProvider.openai.apiKeyKeychainAccount).trimmingCharacters(in: .whitespacesAndNewlines)

        // Respect active provider when it supports native image generation, otherwise gracefully fall back to whichever image key is saved in Keychain
        var order: [AIProvider] = []
        if preferredProvider == .openai {
            if !openaiKey.isEmpty { order.append(.openai) }
            if !geminiKey.isEmpty { order.append(.gemini) }
        } else {
            if !geminiKey.isEmpty { order.append(.gemini) }
            if !openaiKey.isEmpty { order.append(.openai) }
        }

        guard !order.isEmpty else {
            throw NSError(
                domain: "QuillPress.AI",
                code: 401,
                userInfo: [NSLocalizedDescriptionKey: "Add a Google Gemini or OpenAI API key in Preferences → AI & OAuth to generate unique AI cover images."]
            )
        }

        var lastError: Error?
        for provider in order {
            do {
                if provider == .gemini {
                    let imgData = try await generateCoverViaGemini(prompt: artPrompt, apiKey: geminiKey)
                    return (imgData, "Gemini AI")
                } else if provider == .openai {
                    let imgData = try await generateCoverViaOpenAI(prompt: artPrompt, apiKey: openaiKey)
                    return (imgData, "OpenAI Image")
                }
            } catch {
                lastError = error
            }
        }

        throw lastError ?? NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not generate an AI cover image."])
    }

    private static func generateCoverViaGemini(prompt: String, apiKey: String) async throws -> Data {
        // 1. Try Gemini native image generation (`gemini-2.5-flash-image`)
        if let url = try? buildURL(
            "https://generativelanguage.googleapis.com",
            path: "/v1beta/models/gemini-2.5-flash-image:generateContent",
            queryItems: [URLQueryItem(name: "key", value: apiKey)],
            errorMessage: "Invalid Gemini image endpoint."
        ) {
            var req = URLRequest(url: url, timeoutInterval: 60)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "contents": [["parts": [["text": prompt]]]],
                "generationConfig": [
                    "responseModalities": ["IMAGE"]
                ]
            ])
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let candidates = json["candidates"] as? [[String: Any]],
               let content = candidates.first?["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]] {
                for part in parts {
                    if let inline = part["inlineData"] as? [String: Any],
                       let b64 = inline["data"] as? String,
                       let imgData = Data(base64Encoded: b64) {
                        return imgData
                    }
                }
            }
        }

        // 2. Fallback to Imagen 3 (`imagen-3.0-generate-002:predict`)
        let url = try buildURL(
            "https://generativelanguage.googleapis.com",
            path: "/v1beta/models/imagen-3.0-generate-002:predict",
            queryItems: [URLQueryItem(name: "key", value: apiKey)],
            errorMessage: "Invalid Imagen endpoint."
        )
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "instances": [["prompt": prompt]],
            "parameters": ["sampleCount": 1, "aspectRatio": "16:9"]
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw NSError(domain: "QuillPress.AI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Gemini Image API returned HTTP \(http.statusCode)."])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let preds = json["predictions"] as? [[String: Any]],
              let b64 = preds.first?["bytesBase64Encoded"] as? String,
              let imgData = Data(base64Encoded: b64) else {
            throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "Gemini did not return an image payload."])
        }
        return imgData
    }

    private static func generateCoverViaOpenAI(prompt: String, apiKey: String) async throws -> Data {
        let url = try buildURL("https://api.openai.com", path: "/v1/images/generations", errorMessage: "Invalid OpenAI image endpoint.")
        for (model, size) in [("gpt-image-1", "1536x1024"), ("dall-e-3", "1792x1024")] {
            var req = URLRequest(url: url, timeoutInterval: 75)
            req.httpMethod = "POST"
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            var body: [String: Any] = ["model": model, "prompt": prompt, "n": 1, "size": size]
            if model == "dall-e-3" {
                body["response_format"] = "b64_json"
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let arr = json["data"] as? [[String: Any]],
                  let first = arr.first else {
                continue
            }
            if let b64 = first["b64_json"] as? String, let imgData = Data(base64Encoded: b64) {
                return imgData
            }
            if let urlStr = first["url"] as? String, let imgURL = URL(string: urlStr),
               let (imgData, _) = try? await URLSession.shared.data(from: imgURL) {
                return imgData
            }
        }
        throw NSError(domain: "QuillPress.AI", code: 500, userInfo: [NSLocalizedDescriptionKey: "OpenAI image generation did not succeed."])
    }
}

actor UsageMeter {
    static let shared = UsageMeter()
    static func tokens(_ text: String) -> Int { (text.utf8.count + 3) / 4 }
    func charge(_ count: Int, enforce: Bool) throws {
        let defaults = UserDefaults.standard
        let limit = defaults.integer(forKey: "qp.studio.limit")
        let total = defaults.integer(forKey: "qp.studio.used") + count
        if enforce && limit > 0 && total > limit { throw StudioError("Estimated text usage limit reached. Review Tools before continuing.") }
        defaults.set(total, forKey: "qp.studio.used")
    }
}
