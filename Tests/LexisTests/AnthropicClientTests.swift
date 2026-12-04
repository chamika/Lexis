import XCTest
@testable import Lexis

final class AnthropicClientTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        StubProtocol.responses = []
        StubProtocol.requests = []
        StubProtocol.bodies = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        session = URLSession(configuration: config)
    }

    private func ok(_ text: String, stop: String = "end_turn", thinking: Bool = false) -> (Int, String) {
        let escaped = String(data: try! JSONEncoder().encode(text), encoding: .utf8)!
        let thinkingBlock = thinking ? #"{"type":"thinking","thinking":"","signature":"sig"},"# : ""
        return (200, #"{"id":"msg_1","type":"message","role":"assistant","content":[\#(thinkingBlock){"type":"text","text":\#(escaped)}],"stop_reason":"\#(stop)"}"#)
    }

    private func client(_ base: String = "https://example.com/v1", key: String = "k") throws -> AnthropicClient {
        try AnthropicClient.make(baseURLString: base, apiKey: key, session: session)
    }

    func testRequestShape() async throws {
        StubProtocol.responses = [ok("Hi")]
        let out = try await client(key: "sk-ant-test").complete(model: "m1", messages: [.system("S1"), .system("S2"), .user("U")], temperature: 0)
        XCTAssertEqual(out, "Hi")
        let req = try XCTUnwrap(StubProtocol.requests.first)
        XCTAssertEqual(req.url?.absoluteString, "https://example.com/v1/messages")
        XCTAssertEqual(req.httpMethod, "POST")
        XCTAssertEqual(req.value(forHTTPHeaderField: "x-api-key"), "sk-ant-test")
        XCTAssertEqual(req.value(forHTTPHeaderField: "anthropic-version"), AnthropicClient.apiVersion)
        XCTAssertNil(req.value(forHTTPHeaderField: "Authorization"))
        let body = try XCTUnwrap(StubProtocol.bodies.first)
        XCTAssertEqual(body["model"] as? String, "m1")
        XCTAssertEqual(body["max_tokens"] as? Int, AnthropicClient.maxTokens)
        XCTAssertEqual(body["system"] as? String, "S1\n\nS2")
        XCTAssertNil(body["temperature"], "current Claude models reject non-default temperature")
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages, [["role": "user", "content": "U"]])
    }

    func testEndpointNormalization() throws {
        XCTAssertEqual(try client("https://api.anthropic.com/v1/").endpoint.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(try client("https://api.anthropic.com").endpoint.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(try client("http://localhost:4000/v1/messages").endpoint.absoluteString, "http://localhost:4000/v1/messages")
        XCTAssertEqual(try client("https://gw.example.com/anthropic").endpoint.absoluteString, "https://gw.example.com/anthropic/v1/messages")
    }

    func testNoKeyHeaderOrSystemWhenAbsent() async throws {
        StubProtocol.responses = [ok("x")]
        _ = try await client("http://localhost:4000", key: "").complete(model: "m", messages: [.user("u")], temperature: nil)
        XCTAssertNil(StubProtocol.requests.first?.value(forHTTPHeaderField: "x-api-key"))
        XCTAssertNil(StubProtocol.bodies.first?["system"])
    }

    func testThinkingBlocksSkipped() async throws {
        StubProtocol.responses = [ok("Fixed text.", thinking: true)]
        let out = try await client().complete(model: "m", messages: [.user("u")], temperature: nil)
        XCTAssertEqual(out, "Fixed text.")
    }

    func testAPIErrorMessageSurfaced() async throws {
        StubProtocol.responses = [(401, #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#)]
        do {
            _ = try await client(key: "bad").complete(model: "m", messages: [.user("u")], temperature: 0)
            XCTFail("expected error")
        } catch let e as LexisError {
            XCTAssertEqual(e, .http(status: 401, message: "invalid x-api-key"))
        }
    }

    func testTruncatedResponseIsError() async throws {
        StubProtocol.responses = [ok("partial", stop: "max_tokens")]
        do {
            _ = try await client().complete(model: "m", messages: [.user("u")], temperature: 0)
            XCTFail("expected error")
        } catch let e as LexisError { XCTAssertEqual(e, .truncated) }
    }

    func testRefusalIsError() async throws {
        StubProtocol.responses = [(200, #"{"content":[],"stop_reason":"refusal","stop_details":{"type":"refusal","category":null,"explanation":"nope"}}"#)]
        do {
            _ = try await client().complete(model: "m", messages: [.user("u")], temperature: 0)
            XCTFail("expected error")
        } catch let e as LexisError { XCTAssertEqual(e, .refused("nope")) }
    }

    func testEmptyContentIsError() async throws {
        StubProtocol.responses = [ok("  ")]
        do {
            _ = try await client().complete(model: "m", messages: [.user("u")], temperature: 0)
            XCTFail("expected error")
        } catch let e as LexisError { XCTAssertEqual(e, .emptyResponse) }
    }

    func testProviderFactory() throws {
        XCTAssertTrue(try APIProvider.anthropic.makeClient(baseURLString: "https://api.anthropic.com/v1", apiKey: "k") is AnthropicClient)
        XCTAssertTrue(try APIProvider.openAI.makeClient(baseURLString: "https://api.openai.com/v1", apiKey: "k") is OpenAIClient)
        XCTAssertThrowsError(try APIProvider.anthropic.makeClient(baseURLString: "not a url", apiKey: ""))
    }
}
