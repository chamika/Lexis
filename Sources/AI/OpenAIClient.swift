import Foundation

struct ChatMessage: Codable, Sendable, Equatable {
    let role: String
    let content: String

    static func system(_ content: String) -> ChatMessage { .init(role: "system", content: content) }
    static func user(_ content: String) -> ChatMessage { .init(role: "user", content: content) }
}

/// Anything that can turn a list of chat messages into a reply. `OpenAIClient` and `AnthropicClient`
/// are the real ones; tests inject a fake.
protocol ChatCompleting: Sendable {
    func complete(model: String, messages: [ChatMessage], temperature: Double?) async throws -> String
}

enum LexisError: LocalizedError, Equatable {
    case notConfigured(String)
    case invalidBaseURL(String)
    case http(status: Int, message: String)
    case emptyResponse
    case truncated
    case refused(String?)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured(let what): return "Lexis isn't configured: \(what). Open Settings from the menu bar."
        case .invalidBaseURL(let s): return "Invalid API base URL: \(s)"
        case .http(let status, let message): return "API error \(status): \(message)"
        case .emptyResponse: return "The model returned an empty response."
        case .truncated: return "The response hit the model's output limit, so it was cut off. Try a shorter selection."
        case .refused(let why): return "The model declined this request" + (why.map { ": \($0)" } ?? ".")
        case .transport(let message): return message
        }
    }
}

/// Minimal client for any OpenAI-compatible `/chat/completions` endpoint
/// (OpenAI, OpenRouter, Ollama, LM Studio, vLLM, ...).
struct OpenAIClient: ChatCompleting {
    let baseURL: URL
    let apiKey: String
    var session: URLSession = .shared
    var timeout: TimeInterval = 120

    init(baseURL: URL, apiKey: String, session: URLSession = .shared, timeout: TimeInterval = 120) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.session = session
        self.timeout = timeout
    }

    static func make(baseURLString: String, apiKey: String, session: URLSession = .shared) throws -> OpenAIClient {
        OpenAIClient(baseURL: try HTTPJSON.validatedBaseURL(baseURLString), apiKey: apiKey, session: session)
    }

    var endpoint: URL {
        // Accept base URLs with or without a trailing slash, and with the full path already given.
        let s = HTTPJSON.trimmed(baseURL)
        if s.hasSuffix("/chat/completions") { return URL(string: s)! }
        return URL(string: s + "/chat/completions")!
    }

    struct RequestBody: Encodable {
        let model: String
        let messages: [ChatMessage]
        let temperature: Double?
        let stream = false

        enum CodingKeys: String, CodingKey { case model, messages, temperature, stream }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(model, forKey: .model)
            try c.encode(messages, forKey: .messages)
            try c.encodeIfPresent(temperature, forKey: .temperature)
            try c.encode(stream, forKey: .stream)
        }
    }

    struct ResponseBody: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    func complete(model: String, messages: [ChatMessage], temperature: Double?) async throws -> String {
        do {
            return try await send(model: model, messages: messages, temperature: temperature)
        } catch LexisError.http(let status, let message)
            where status == 400 && temperature != nil && message.localizedCaseInsensitiveContains("temperature") {
            // Some reasoning models only accept the default temperature; retry without it.
            return try await send(model: model, messages: messages, temperature: nil)
        }
    }

    private func send(model: String, messages: [ChatMessage], temperature: Double?) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(RequestBody(model: model, messages: messages, temperature: temperature))

        let data = try await HTTPJSON.send(request, session: session)
        let decoded = try HTTPJSON.decode(ResponseBody.self, from: data)
        guard let content = decoded.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LexisError.emptyResponse
        }
        return content
    }
}
