import Foundation
import Testing

@testable import AIProductClassification

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

@Test(arguments: YarnColor.allCases)
func categories(_ color: YarnColor) async throws {
  let client = MockHTTPClient([reply(#"{"color":"\#(color.rawValue)"}"#)])
  #expect(try await client.classifier().classify(input()).color == color)
}

@Test func invalidResults() async {
  let cases: [(HTTPResponse, ClassificationError)] = [
    (reply(#"{"color":"turkus"}"#), .unsupportedCategory),
    (reply(#"{"color":"szary","extra":"!"}"#), .invalidResponse),
    (reply(#"{"color":"szary","color":"biały"}"#), .invalidResponse),
    (reply("{}"), .incompleteResponse), (reply("szary"), .invalidResponse),
    (reply("", finish: "length"), .incompleteResponse),
    (.init(status: 200, body: Data("bad".utf8)), .invalidResponse),
    (.init(status: 200, body: Data(#"{"error":{"code":402}}"#.utf8)), .insufficientFunds),
  ]
  for (response, error) in cases {
    await #expect(throws: error) {
      try await MockHTTPClient([response]).classifier().classify(input())
    }
  }
}

private actor BatchClient: HTTPClient {
  var peak = 0
  var started = 0
  private var active = 0
  private var gate: CheckedContinuation<Void, Never>?
  private let cancel: Bool

  init(cancel: Bool = false) { self.cancel = cancel }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    active += 1
    started += 1
    peak = max(active, peak)
    defer { active -= 1 }
    if cancel { try await Task.sleep(for: .seconds(30)) }
    if started == 1 {
      await withCheckedContinuation { gate = $0 }
    } else {
      gate?.resume()
      gate = nil
    }
    let body = String(decoding: request.httpBody!, as: UTF8.self)
    if body.contains("FAIL_ITEM") { return .init(status: 400, body: Data()) }
    return body.contains("RED_ITEM") ? reply(#"{"color":"czerwony"}"#) : reply()
  }
}

@Test(.timeLimit(.minutes(1))) func batches() async throws {
  let client = BatchClient()
  let classifier = YarnColorClassifier(
    provider: OpenRouterProvider(
      configuration: .init(apiKey: "test", maxConcurrentRequests: 2), httpClient: client))
  let inputs = [input(), input("FAIL_ITEM"), input("RED_ITEM"), input()]
  async let first = classifier.classify(inputs)
  async let second = classifier.classify(inputs)
  for results in await [first, second] {
    #expect(try results[0].get().color == .gray)
    #expect(throws: ClassificationError.providerError(status: 400)) { try results[1].get() }
    #expect(try results[2].get().color == .red)
    #expect(try results[3].get().color == .gray)
  }
  #expect(await client.peak == 2)
  #expect(await client.started == 8)
  #expect(await classifier.classify([]).isEmpty)
}

@Test(.timeLimit(.minutes(1))) func cancelledBatch() async {
  let client = BatchClient(cancel: true)
  let classifier = YarnColorClassifier(
    provider: OpenRouterProvider(
      configuration: .init(apiKey: "test", maxConcurrentRequests: 1), httpClient: client))
  let task = Task { await classifier.classify([input(), input(), input()]) }
  while await client.started == 0 { await Task.yield() }
  task.cancel()
  let results = await task.value
  #expect(results.count == 3)
  for result in results {
    #expect(throws: CancellationError.self) { try result.get() }
  }
  #expect(await client.started == 1)
}
