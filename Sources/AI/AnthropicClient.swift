import Foundation

/// Minimal client for the Anthropic Messages API (`POST /v1/messages`): the Anthropic API itself,
/// and gateways or proxies that expose the same endpoint.
struct AnthropicClient: ChatCompleting {
    static let apiVersion = "2023-06-01"
    /// Non-streaming requests: high enough for long selections plus any thinking tokens, low enough
    /// to finish inside the request timeout.
    static let maxTokens = 16_000

    let baseURL: URL
    let apiKey: String
    var session: URLSession = .shared
    var timeout: TimeInterval = 120

    static func make(baseURLString: String, apiKey: String, session: URLSession = .shared) throws -> AnthropicClient {
        AnthropicClient(baseURL: try HTTPJSON.validatedBaseURL(baseURLString), apiKey: apiKey, session: session)
    }

    /// Accepts `https://host`, `https://host/v1` or the full `https://host/v1/messages`.
    var endpoint: URL {
        let s = HTTPJSON.trimmed(baseURL)
        if s.hasSuffix("/messages") { return URL(string: s)! }
        if s.hasSuffix("/v1") { return URL(string: s + "/messages")! }
        return URL(string: s + "/v1/messages")!
    }

    struct RequestBody: Encodable {
        struct Message: Encodable { let role: String; let content: String }
        let model: String
        let max_tokens: Int
        let system: String?
        let messages: [Message]

        func encode(to encoder: Encoder) throws {
            enum K: String, CodingKey { case model, max_tokens, system, messages }
            var c = encoder.container(keyedBy: K.self)
            try c.encode(model, forKey: .model)
            try c.encode(max_tokens, forKey: .max_tokens)
            try c.encodeIfPresent(system, forKey: .system)
            try c.encode(messages, forKey: .messages)
        }
    }

    struct ResponseBody: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        struct StopDetails: Decodable { let explanation: String? }
        let content: [Block]
        let stop_reason: String?
        let stop_details: StopDetails?
    }

    /// Builds the request body. The Messages API takes system prompts as a top-level field, not as
    /// messages.
    static func body(model: String, messages: [ChatMessage]) -> RequestBody {
        let system = messages.filter { $0.role == "system" }.map(\.content).joined(separator: "\n\n")
        return RequestBody(
            model: model,
            max_tokens: maxTokens,
            system: system.isEmpty ? nil : system,
            messages: messages.filter { $0.role != "system" }.map { .init(role: $0.role, content: $0.content) }
        )
    }

    /// `temperature` is ignored: current Claude models reject non-default sampling values with a 400.
    func complete(model: String, messages: [ChatMessage], temperature: Double?) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        }
        request.httpBody = try JSONEncoder().encode(Self.body(model: model, messages: messages))

        let data = try await HTTPJSON.send(request, session: session)
        let decoded = try HTTPJSON.decode(ResponseBody.self, from: data)

        switch decoded.stop_reason {
        case "refusal": throw LexisError.refused(decoded.stop_details?.explanation)
        // A cut-off proofread would silently drop the end of the user's text on Replace.
        case "max_tokens": throw LexisError.truncated
        default: break
        }
        // Skip thinking blocks; only text blocks are the answer.
        let content = decoded.content.filter { $0.type == "text" }.compactMap(\.text).joined()
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LexisError.emptyResponse
        }
        return content
    }
}
