import Foundation

/// Which wire protocol Lexis speaks. Each provider keeps its own base URL, key and models in Settings.
enum APIProvider: String, CaseIterable, Identifiable, Sendable {
    case openAI
    case anthropic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openAI: return "OpenAI-compatible"
        case .anthropic: return "Anthropic-compatible"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        }
    }

    var defaultModel: String {
        switch self {
        case .openAI: return "gpt-4o-mini"
        case .anthropic: return "claude-opus-5-5"
        }
    }

    var keyPrompt: String {
        switch self {
        case .openAI: return "sk-… (optional for local servers)"
        case .anthropic: return "sk-ant-… (optional for local servers)"
        }
    }

    var help: String {
        switch self {
        case .openAI:
            return "Uses /chat/completions. Works with OpenAI, OpenRouter, Ollama (http://localhost:11434/v1), LM Studio (http://localhost:1234/v1) and similar."
        case .anthropic:
            return "Uses the Anthropic Messages API (/v1/messages). Works with the Anthropic API and gateways or proxies that expose the same endpoint."
        }
    }

    func makeClient(baseURLString: String, apiKey: String, session: URLSession = .shared) throws -> ChatCompleting {
        switch self {
        case .openAI: return try OpenAIClient.make(baseURLString: baseURLString, apiKey: apiKey, session: session)
        case .anthropic: return try AnthropicClient.make(baseURLString: baseURLString, apiKey: apiKey, session: session)
        }
    }
}

/// Plumbing shared by the provider clients.
enum HTTPJSON {
    static func validatedBaseURL(_ string: String) throws -> URL {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host != nil else {
            throw LexisError.invalidBaseURL(trimmed)
        }
        return url
    }

    /// `base` without trailing slashes.
    static func trimmed(_ base: URL) -> String {
        var s = base.absoluteString
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    /// Both APIs report errors as `{"error": {"message": ...}}`.
    struct ErrorBody: Decodable {
        struct Err: Decodable { let message: String? }
        let error: Err?
    }

    /// Sends the request and returns the body of a 2xx response. Maps cancellation, transport
    /// failures and HTTP errors to `CancellationError` / `LexisError`.
    static func send(_ request: URLRequest, session: URLSession) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw LexisError.transport(error.localizedDescription)
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let apiMessage = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error?.message
            let fallback = String(data: data.prefix(500), encoding: .utf8) ?? ""
            throw LexisError.http(status: status, message: apiMessage ?? (fallback.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: status) : fallback))
        }
        return data
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw LexisError.transport("Unexpected response from the API: \(error.localizedDescription)")
        }
    }
}
