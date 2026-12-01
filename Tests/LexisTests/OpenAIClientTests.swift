import XCTest
@testable import Lexis

/// Serves canned responses and records requests.
final class StubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responses: [(Int, String)] = []
    nonisolated(unsafe) static var requests: [URLRequest] = []
    nonisolated(unsafe) static var bodies: [[String: Any]] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buf = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buf, maxLength: buf.count)
                if n <= 0 { break }
                data.append(buf, count: n)
            }
            stream.close()
            Self.bodies.append((try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:])
        }
        let (status, body) = Self.responses.isEmpty ? (500, "{}") : Self.responses.removeFirst()
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class OpenAIClientTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        StubProtocol.responses = []
        StubProtocol.requests = []
        StubProtocol.bodies = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        session = URLSession(configuration: config)
    }

    private func ok(_ content: String) -> (Int, String) {
        let escaped = String(data: try! JSONEncoder().encode(content), encoding: .utf8)!
        return (200, #"{"choices":[{"message":{"role":"assistant","content":\#(escaped)}}]}"#)
    }

    func testRequestShape() async throws {
        StubProtocol.responses = [ok("Hi")]
        let client = try OpenAIClient.make(baseURLString: "https://example.com/v1/", apiKey: "sk-test", session: session)
        let out = try await client.complete(model: "m1", messages: [.system("S"), .user("U")], temperature: 0)
        XCTAssertEqual(out, "Hi")
        let req = try XCTUnwrap(StubProtocol.requests.first)
        XCTAssertEqual(req.url?.absoluteString, "https://example.com/v1/chat/completions")
        XCTAssertEqual(req.httpMethod, "POST")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        let body = try XCTUnwrap(StubProtocol.bodies.first)
        XCTAssertEqual(body["model"] as? String, "m1")
        XCTAssertEqual(body["temperature"] as? Double, 0)
        XCTAssertEqual(body["stream"] as? Bool, false)
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages, [["role": "system", "content": "S"], ["role": "user", "content": "U"]])
    }

    func testNoAuthHeaderWithoutKey() async throws {
        StubProtocol.responses = [ok("x")]
        let client = try OpenAIClient.make(baseURLString: "http://localhost:11434/v1", apiKey: "", session: session)
        _ = try await client.complete(model: "m", messages: [.user("u")], temperature: nil)
        XCTAssertNil(StubProtocol.requests.first?.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(StubProtocol.bodies.first?["temperature"])
    }

    func testAPIErrorMessageSurfaced() async throws {
        StubProtocol.responses = [(401, #"{"error":{"message":"Incorrect API key provided"}}"#)]
        let client = try OpenAIClient.make(baseURLString: "https://example.com/v1", apiKey: "bad", session: session)
        do {
            _ = try await client.complete(model: "m", messages: [.user("u")], temperature: 0)
            XCTFail("expected error")
        } catch let e as LexisError {
            XCTAssertEqual(e, .http(status: 401, message: "Incorrect API key provided"))
        }
    }

    func testRetriesWithoutTemperatureWhenRejected() async throws {
        StubProtocol.responses = [
            (400, #"{"error":{"message":"Unsupported value: 'temperature' does not support 0"}}"#),
            ok("done"),
        ]
        let client = try OpenAIClient.make(baseURLString: "https://example.com/v1", apiKey: "k", session: session)
        let out = try await client.complete(model: "m", messages: [.user("u")], temperature: 0)
        XCTAssertEqual(out, "done")
        XCTAssertEqual(StubProtocol.bodies.count, 2)
        XCTAssertNil(StubProtocol.bodies[1]["temperature"])
    }

    func testEmptyContentIsError() async throws {
        StubProtocol.responses = [ok("   ")]
        let client = try OpenAIClient.make(baseURLString: "https://example.com/v1", apiKey: "k", session: session)
        do {
            _ = try await client.complete(model: "m", messages: [.user("u")], temperature: 0)
            XCTFail("expected error")
        } catch let e as LexisError { XCTAssertEqual(e, .emptyResponse) }
    }

    func testInvalidBaseURL() {
        XCTAssertThrowsError(try OpenAIClient.make(baseURLString: "not a url", apiKey: ""))
        XCTAssertThrowsError(try OpenAIClient.make(baseURLString: "ftp://x.com", apiKey: ""))
    }
}
