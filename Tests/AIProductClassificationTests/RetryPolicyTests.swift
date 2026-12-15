import Foundation
import Testing

@testable import AIProductClassification

@Test func statusErrors() async {
  let cases: [Int: ClassificationError] = [
    400: .providerError(status: 400), 401: .invalidAPIKey, 402: .insufficientFunds,
    403: .providerError(status: 403), 429: .rateLimited, 504: .timeout,
    500: .providerError(status: 500),
  ]
  for (status, error) in cases {
    let client = MockHTTPClient(
      Array(repeating: HTTPResponse(status: status, body: Data()), count: 4))
    await #expect(throws: error) { try await client.classifier().classify(input()) }
    #expect(await client.requests.count == ([429, 500].contains(status) ? 4 : 1))
  }
}

@Test func retry() async throws {
  let client = MockHTTPClient(
    [
      .init(status: 429, body: Data(), retryAfter: "7"),
      .init(status: 503, body: Data()), reply(),
    ], errors: [.cannotConnectToHost])
  _ = try await client.classifier().classify(input())
  let delays = await client.delays
  try #require(delays.count == 3)
  #expect((Duration.milliseconds(500) ... .seconds(1)).contains(delays[0]))
  #expect(delays[1] == .seconds(7))
  #expect((Duration.seconds(2) ... .seconds(4)).contains(delays[2]))
  #expect(
    RetryPolicy.minimumDelay("Thu, 01 Jan 1970 00:01:00 GMT", now: Date(timeIntervalSince1970: 10))
      == 50)
}

@Test func ambiguousFailures() async {
  for code in [URLError.Code.networkConnectionLost, .timedOut] {
    let client = MockHTTPClient(errors: [code])
    let expected = code == .timedOut ? ClassificationError.timeout : .networkError
    await #expect(throws: expected) { try await client.classifier().classify(input()) }
    #expect(await client.requests.count == 1)
  }
}

@Test func cancelDuringRetry() async {
  let client = MockHTTPClient([.init(status: 502, body: Data()), reply()])
  let provider = OpenRouterProvider(
    configuration: .init(apiKey: "test"), httpClient: client,
    retry: RetryPolicy { _ in withUnsafeCurrentTask { $0?.cancel() } })
  let task = Task { try await YarnColorClassifier(provider: provider).classify(input()) }
  await #expect(throws: CancellationError.self) { try await task.value }
  #expect(await client.requests.count == 1)
}

@Test func excessiveRetryAfter() async {
  let client = MockHTTPClient([.init(status: 429, body: Data(), retryAfter: "90000")])
  await #expect(throws: ClassificationError.rateLimited) {
    try await client.classifier().classify(input())
  }
  #expect(await client.delays.isEmpty)
}
