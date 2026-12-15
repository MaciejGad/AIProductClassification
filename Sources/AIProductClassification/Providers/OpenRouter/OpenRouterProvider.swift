import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

public struct OpenRouterProvider: AIProvider {
  private let configuration: OpenRouterConfiguration
  private let httpClient: any HTTPClient
  private let limiter: RequestLimiter
  private let retry: RetryPolicy

  public var maxConcurrentRequests: Int { configuration.maxConcurrentRequests }

  public init(
    configuration: OpenRouterConfiguration, httpClient: any HTTPClient = URLSessionHTTPClient()
  ) {
    self.init(configuration: configuration, httpClient: httpClient, retry: .standard)
  }

  init(configuration: OpenRouterConfiguration, httpClient: any HTTPClient, retry: RetryPolicy) {
    self.configuration = configuration
    self.httpClient = httpClient
    self.limiter = RequestLimiter(limit: configuration.maxConcurrentRequests)
    self.retry = retry
  }

  public func complete(_ request: AIRequest) async throws -> AIResponse {
    try Task.checkCancellation()
    try configuration.validate()
    return try await limiter.withPermit {
      let urlRequest = try configuration.makeRequest(request)
      var attempt = 0
      while true {
        try Task.checkCancellation()
        let response: HTTPResponse
        do {
          response = try await httpClient.send(urlRequest)
        } catch {
          if Task.isCancelled || error is CancellationError
            || (error as? URLError)?.code == .cancelled
          {
            throw CancellationError()
          }
          guard let urlError = error as? URLError else { throw ClassificationError.networkError }
          if urlError.code == .timedOut { throw ClassificationError.timeout }
          guard [.cannotFindHost, .cannotConnectToHost, .dnsLookupFailed].contains(urlError.code),
            attempt < configuration.maxRetries
          else { throw ClassificationError.networkError }
          try await retry.wait(attempt: attempt)
          attempt += 1
          continue
        }
        try Task.checkCancellation()
        if [429, 500, 502, 503].contains(response.status), attempt < configuration.maxRetries {
          let minimum = RetryPolicy.minimumDelay(response.retryAfter) ?? 0
          // Do not retry early when the server asks us to wait more than a day.
          guard minimum <= 86_400 else { throw ClassificationError(status: response.status) }
          try await retry.wait(attempt: attempt, minimum: minimum)
          attempt += 1
          continue
        }
        guard (200..<300).contains(response.status) else {
          throw ClassificationError(status: response.status)
        }
        guard let decoded = try? JSONDecoder().decode(OpenRouterResponse.self, from: response.body)
        else {
          throw ClassificationError.invalidResponse
        }
        return try decoded.result(defaultModel: configuration.model)
      }
    }
  }
}
