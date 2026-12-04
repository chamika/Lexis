import Foundation
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    enum Key {
        static let provider = "provider"

        /// Each provider keeps its own base URL, models and API key. The OpenAI keys are the
        /// unprefixed names Lexis used before it supported more than one provider.
        static func baseURL(_ p: APIProvider) -> String { prefixed(p, "baseURL") }
        static func proofreadModel(_ p: APIProvider) -> String { prefixed(p, "proofreadModel") }
        static func rewriteModel(_ p: APIProvider) -> String { prefixed(p, "rewriteModel") }
        static func apiKeyAccount(_ p: APIProvider) -> String { p == .openAI ? "api-key" : "\(p.rawValue)-api-key" }

        private static func prefixed(_ p: APIProvider, _ name: String) -> String {
            p == .openAI ? name : "\(p.rawValue).\(name)"
        }
    }

    private let defaults: UserDefaults
    /// Set while loading a provider's values so the didSet observers don't write them straight back.
    private var loading = false

    @Published var provider: APIProvider {
        didSet {
            defaults.set(provider.rawValue, forKey: Key.provider)
            if provider != oldValue { load(provider) }
        }
    }
    @Published var baseURL: String = "" {
        didSet { if !loading { defaults.set(baseURL, forKey: Key.baseURL(provider)) } }
    }
    @Published var proofreadModel: String = "" {
        didSet { if !loading { defaults.set(proofreadModel, forKey: Key.proofreadModel(provider)) } }
    }
    @Published var rewriteModel: String = "" {
        didSet { if !loading { defaults.set(rewriteModel, forKey: Key.rewriteModel(provider)) } }
    }
    @Published var apiKey: String = "" {
        didSet { if !loading { Keychain.write(apiKey, account: Key.apiKeyAccount(provider)) } }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        provider = defaults.string(forKey: Key.provider).flatMap(APIProvider.init(rawValue:)) ?? .openAI
        load(provider)
    }

    private func load(_ p: APIProvider) {
        loading = true
        defer { loading = false }
        baseURL = defaults.string(forKey: Key.baseURL(p)) ?? p.defaultBaseURL
        proofreadModel = defaults.string(forKey: Key.proofreadModel(p)) ?? p.defaultModel
        rewriteModel = defaults.string(forKey: Key.rewriteModel(p)) ?? p.defaultModel
        apiKey = Keychain.read(Key.apiKeyAccount(p)) ?? ""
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
        let client = try provider.makeClient(baseURLString: trimmedBase, apiKey: apiKey)
        return LexisEngine(
            client: client,
            proofreadModel: pModel,
            rewriteModel: rModel.isEmpty ? pModel : rModel,
            humanizerSkill: try Prompts.loadHumanizerSkill()
        )
    }
}
