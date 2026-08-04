import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum AIProvider: String, CaseIterable, Identifiable {
    case off
    case claude
    case openAI
    case apple

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Off (abstract only)"
        case .claude: return "Claude"
        case .openAI: return "OpenAI"
        case .apple: return "Apple Intelligence (on-device)"
        }
    }
}

struct PaperSummary: Codable {
    var tldr: String
    var whyItMatters: String
    var keyPoints: [String]

    enum CodingKeys: String, CodingKey {
        case tldr
        case whyItMatters = "why_it_matters"
        case keyPoints = "key_points"
    }
}

enum SummaryError: LocalizedError {
    case missingKey(String)
    case badResponse(String)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .missingKey(let provider):
            return "No \(provider) API key set. Add one in Settings."
        case .badResponse(let detail):
            return detail
        case .unsupported(let detail):
            return detail
        }
    }
}

enum SummaryService {

    static var currentProvider: AIProvider {
        AIProvider(rawValue: PaperStore.aiProviderRawValue) ?? .off
    }

    static func summary(for paper: Paper) async throws -> PaperSummary {
        let provider = currentProvider
        let cacheKey = "\(provider.rawValue)|\(paper.id)"
        if let data = PaperStore.cachedSummaryData(for: cacheKey),
           let cached = try? JSONDecoder().decode(PaperSummary.self, from: data) {
            return cached
        }

        let summary: PaperSummary
        switch provider {
        case .off:
            throw SummaryError.unsupported("AI summaries are turned off.")
        case .claude:
            summary = try await claudeSummary(for: paper)
        case .openAI:
            summary = try await openAISummary(for: paper)
        case .apple:
            summary = try await appleSummary(for: paper)
        }

        if let data = try? JSONEncoder().encode(summary) {
            PaperStore.storeSummaryData(data, for: cacheKey)
        }
        return summary
    }

    // MARK: - Prompt

    private static func userPrompt(for paper: Paper) -> String {
        """
        Summarize this research paper for a curious non-specialist reading it over morning coffee.

        Title: \(paper.title)
        Authors: \(paper.authors.joined(separator: ", "))
        Field: \(paper.categories.joined(separator: ", "))

        Abstract:
        \(paper.abstract)

        Produce:
        - "tldr": 2-3 plain-English sentences explaining what the paper found or built.
        - "why_it_matters": 1-2 sentences on why this is interesting or what it could change.
        - "key_points": 3-5 short bullet points with the most interesting specifics.

        Avoid jargon; when a technical term is unavoidable, briefly gloss it.
        """
    }

    private static let jsonSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "tldr": ["type": "string"],
            "why_it_matters": ["type": "string"],
            "key_points": ["type": "array", "items": ["type": "string"]],
        ],
        "required": ["tldr", "why_it_matters", "key_points"],
        "additionalProperties": false,
    ]

    // MARK: - Claude

    private static func claudeSummary(for paper: Paper) async throws -> PaperSummary {
        guard let apiKey = Keychain.read(key: .claudeAPIKey), !apiKey.isEmpty else {
            throw SummaryError.missingKey("Claude")
        }

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": PaperStore.claudeModel,
            "max_tokens": 1024,
            "system": "You summarize scientific papers accurately and engagingly for lay readers.",
            "messages": [["role": "user", "content": userPrompt(for: paper)]],
            "output_config": ["format": ["type": "json_schema", "schema": jsonSchema]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SummaryError.badResponse("No HTTP response from Claude.")
        }
        guard http.statusCode == 200 else {
            let detail = apiErrorMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw SummaryError.badResponse("Claude API error: \(detail)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SummaryError.badResponse("Claude returned malformed JSON.")
        }
        if let stopReason = json["stop_reason"] as? String, stopReason == "refusal" {
            throw SummaryError.badResponse("Claude declined to summarize this paper.")
        }
        guard let content = json["content"] as? [[String: Any]],
              let text = content.first(where: { ($0["type"] as? String) == "text" })?["text"] as? String else {
            throw SummaryError.badResponse("Claude returned no text content.")
        }
        return try decodeSummary(from: text)
    }

    // MARK: - OpenAI

    private static func openAISummary(for paper: Paper) async throws -> PaperSummary {
        guard let apiKey = Keychain.read(key: .openAIAPIKey), !apiKey.isEmpty else {
            throw SummaryError.missingKey("OpenAI")
        }

        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": PaperStore.openAIModel,
            "messages": [
                ["role": "system", "content": "You summarize scientific papers accurately and engagingly for lay readers. Respond with a JSON object with keys tldr (string), why_it_matters (string), key_points (array of strings)."],
                ["role": "user", "content": userPrompt(for: paper)],
            ],
            "response_format": ["type": "json_object"],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SummaryError.badResponse("No HTTP response from OpenAI.")
        }
        guard http.statusCode == 200 else {
            let detail = apiErrorMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw SummaryError.badResponse("OpenAI API error: \(detail)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String else {
            throw SummaryError.badResponse("OpenAI returned no text content.")
        }
        return try decodeSummary(from: text)
    }

    // MARK: - Apple Intelligence

    private static func appleSummary(for paper: Paper) async throws -> PaperSummary {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            // Pattern match rather than `==` so this doesn't depend on the
            // availability enum conforming to Equatable.
            guard case .available = SystemLanguageModel.default.availability else {
                throw SummaryError.unsupported("Apple Intelligence isn't available on this device. Pick another provider in Settings.")
            }
            let session = LanguageModelSession()
            let prompt = userPrompt(for: paper) + "\n\nRespond ONLY with a JSON object with keys tldr (string), why_it_matters (string), key_points (array of strings)."
            let response = try await session.respond(to: prompt)
            return try decodeSummary(from: response.content)
        }
        throw SummaryError.unsupported("Apple Intelligence requires iOS 26 / macOS 26 or later.")
        #else
        throw SummaryError.unsupported("This build doesn't include Apple Intelligence support. Pick another provider in Settings.")
        #endif
    }

    // MARK: - Helpers

    private static func decodeSummary(from text: String) throws -> PaperSummary {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip markdown code fences if the model wrapped its JSON.
        if cleaned.hasPrefix("```") {
            cleaned = cleaned
                .replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let data = cleaned.data(using: .utf8) else {
            throw SummaryError.badResponse("Summary was not valid text.")
        }
        do {
            return try JSONDecoder().decode(PaperSummary.self, from: data)
        } catch {
            throw SummaryError.badResponse("Couldn't parse the model's summary.")
        }
    }

    private static func apiErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any],
              let message = error["message"] as? String else { return nil }
        return message
    }
}
