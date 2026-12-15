import Foundation

public struct OpenRouterConfiguration: Sendable, CustomStringConvertible,
  CustomDebugStringConvertible, CustomReflectable
{
  let apiKey: String
  public let model: String
  public let endpoint: URL
  public let timeout: TimeInterval
  public let maxOutputTokens: Int
  public let temperature: Double?
  public let maxRetries: Int
  public let maxConcurrentRequests: Int
  public let maxImageBytes: Int

  public init(
    apiKey: String, model: String = "qwen/qwen3-vl-30b-a3b-instruct",
    endpoint: URL = URL(string: "https://openrouter.ai/api/v1/chat/completions")!,
    timeout: TimeInterval = 30, maxOutputTokens: Int = 64, temperature: Double? = 0,
    maxRetries: Int = 3, maxConcurrentRequests: Int = 5, maxImageBytes: Int = 10 * 1024 * 1024
  ) {
    self.apiKey = apiKey
    self.model = model
    self.endpoint = endpoint
    self.timeout = timeout
    self.maxOutputTokens = maxOutputTokens
    self.temperature = temperature
    self.maxRetries = maxRetries
    self.maxConcurrentRequests = maxConcurrentRequests
    self.maxImageBytes = maxImageBytes
  }

  public var description: String { "OpenRouterConfiguration(<redacted>)" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: [:]) }

  func validate() throws {
    guard !apiKey.isEmpty, apiKey.utf8.allSatisfy({ (33...126).contains($0) }) else {
      throw ClassificationError.invalidAPIKey
    }
    guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      endpoint.scheme?.lowercased() == "https", !(endpoint.host ?? "").isEmpty,
      endpoint.user == nil, endpoint.password == nil, endpoint.fragment == nil,
      timeout.isFinite, timeout > 0, maxOutputTokens > 0, maxRetries >= 0,
      maxConcurrentRequests > 0, maxImageBytes > 0,
      temperature.map({ (0...2).contains($0) }) ?? true
    else {
      throw ClassificationError.invalidConfiguration
    }
  }
}
