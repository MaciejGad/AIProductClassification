import Foundation

@testable import AIProductClassification

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

let sampleURL = URL(string: "https://example.org/yarn.jpg")!
func input(_ name: String = "Saga", image: ProductImage = .url(sampleURL))
  -> YarnClassificationInput
{
  .init(name: name, description: "<p>Szary&nbsp;marmur</p>", image: image)
}

func reply(
  _ content: String = #"{"color":"szary"}"#, finish: String = "stop", usage: String = "null"
) -> HTTPResponse {
  let encoded = String(decoding: try! JSONEncoder().encode(content), as: UTF8.self)
  let json =
    #"{"model":"actual","choices":[{"finish_reason":"\#(finish)","message":{"content":\#(encoded)}}],"usage":\#(usage)}"#
  return HTTPResponse(status: 200, body: Data(json.utf8))
}

actor MockHTTPClient: HTTPClient {
  var requests: [URLRequest] = []
  var delays: [Duration] = []
  private var responses: [HTTPResponse]
  private var errors: [URLError.Code]

  init(_ responses: [HTTPResponse] = [reply()], errors: [URLError.Code] = []) {
    self.responses = responses
    self.errors = errors
  }

  func send(_ request: URLRequest) throws -> HTTPResponse {
    requests.append(request)
    if !errors.isEmpty { throw URLError(errors.removeFirst()) }
    guard !responses.isEmpty else { throw URLError(.badServerResponse) }
    return responses.removeFirst()
  }

  private func record(_ delay: Duration) { delays.append(delay) }

  nonisolated func classifier(_ config: OpenRouterConfiguration = .init(apiKey: "test"))
    -> YarnColorClassifier
  {
    .init(
      provider: OpenRouterProvider(
        configuration: config, httpClient: self,
        retry: RetryPolicy { await self.record($0) }))
  }
}
