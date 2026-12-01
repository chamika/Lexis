import Foundation
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    enum Key {
        static let baseURL = "baseURL"
        static let proofreadModel = "proofreadModel"
        static let rewriteModel = "rewriteModel"
        static let apiKeyAccount = "api-key"
    }

    static let defaultBaseURL = "https://api.openai.com/v1"
    static let defaultModel = "gpt-4o-mini"

    private let defaults: UserDefaults

    @Published var baseURL: String { didSet { defaults.set(baseURL, forKey: Key.baseURL) } }
    @Published var proofreadModel: String { didSet { defaults.set(proofreadModel, forKey: Key.proofreadModel) } }
    @Published var rewriteModel: String { didSet { defaults.set(rewriteModel, forKey: Key.rewriteModel) } }
    @Published var apiKey: String { didSet { Keychain.write(apiKey, account: Key.apiKeyAccount) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        baseURL = defaults.string(forKey: Key.baseURL) ?? Self.defaultBaseURL
        proofreadModel = defaults.string(forKey: Key.proofreadModel) ?? Self.defaultModel
        rewriteModel = defaults.string(forKey: Key.rewriteModel) ?? Self.defaultModel
        apiKey = Keychain.read(Key.apiKeyAccount) ?? ""
    }

    /// Builds an engine from the current settings. The API key may be empty for local servers.
    func makeEngine() throws -> LexisEngine {
        let trimmedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty else { throw LexisError.notConfigured("no API base URL") }
        let pModel = proofreadModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let rModel = rewriteModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !pModel.isEmpty else { throw LexisError.notConfigured("no proofread model") }
        let isLocal = URL(string: trimmedBase)?.host.map { ["localhost", "127.0.0.1", "::1"].contains($0) } ?? false
        if apiKey.isEmpty && !isLocal { throw LexisError.notConfigured("no API key") }
        let client = try OpenAIClient.make(baseURLString: trimmedBase, apiKey: apiKey)
        return LexisEngine(
            client: client,
            proofreadModel: pModel,
            rewriteModel: rModel.isEmpty ? pModel : rModel,
            humanizerSkill: try Prompts.loadHumanizerSkill()
        )
    }
}
