import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

public struct HTTPResponse: Sendable {
  public let status: Int
  public let body: Data
  public let retryAfter: String?

  public init(status: Int, body: Data, retryAfter: String? = nil) {
    self.status = status
    self.body = body
    self.retryAfter = retryAfter
  }
}

public protocol HTTPClient: Sendable {
  func send(_ request: URLRequest) async throws -> HTTPResponse
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

public struct URLSessionHTTPClient: HTTPClient {
  private static let session = URLSession(
    configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
  public init() {}

  public func send(_ request: URLRequest) async throws -> HTTPResponse {
    let (data, response) = try await Self.session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return HTTPResponse(
      status: http.statusCode, body: data, retryAfter: http.value(forHTTPHeaderField: "Retry-After")
    )
  }
}
