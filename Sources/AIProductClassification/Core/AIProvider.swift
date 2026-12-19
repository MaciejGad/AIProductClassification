import Foundation

public protocol AIProvider: Sendable {
  var maxConcurrentRequests: Int { get }
  func complete(_ request: AIRequest) async throws -> AIResponse
}

extension AIProvider {
  public var maxConcurrentRequests: Int { 5 }
}

public enum ProductImage: Sendable {
  case url(URL)
  case data(Data, mimeType: String)
}

public struct AIRequest: Sendable {
  public let systemPrompt: String
  public let text: String
  /// Nil for text-only classification.
  public let image: ProductImage?
  public let schemaName: String
  public let schema: Data

  public init(
    systemPrompt: String, text: String, image: ProductImage?, schemaName: String, schema: Data
  ) {
    self.systemPrompt = systemPrompt
    self.text = text
    self.image = image
    self.schemaName = schemaName
    self.schema = schema
  }
}

public struct AIResponse: Sendable {
  public let content: String
  public let provider: String
  public let model: String
  public let usage: TokenUsage?
  public let costUSD: Decimal?

  public init(
    content: String, provider: String, model: String, usage: TokenUsage? = nil,
    costUSD: Decimal? = nil
  ) {
    self.content = content
    self.provider = provider
    self.model = model
    self.usage = usage
    self.costUSD = costUSD
  }
}

public struct TokenUsage: Codable, Sendable, Equatable {
  public let inputTokens: Int
  public let outputTokens: Int
  public let totalTokens: Int

  public init(inputTokens: Int, outputTokens: Int, totalTokens: Int) {
    self.inputTokens = inputTokens
    self.outputTokens = outputTokens
    self.totalTokens = totalTokens
  }
}
