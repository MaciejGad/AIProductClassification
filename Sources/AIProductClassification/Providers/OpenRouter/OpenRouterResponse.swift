import Foundation

struct OpenRouterResponse: Decodable {
  struct Choice: Decodable {
    struct Message: Decodable { let content: String? }
    let message: Message?
    let finish_reason: String?
    let error: Failure?
  }
  struct Failure: Decodable { let code: Int }
  struct Usage: Decodable {
    let prompt_tokens: Int?
    let completion_tokens: Int?
    let total_tokens: Int?
    let cost: Decimal?

    var tokens: TokenUsage? {
      guard let prompt_tokens, let completion_tokens, let total_tokens else { return nil }
      return TokenUsage(
        inputTokens: prompt_tokens, outputTokens: completion_tokens, totalTokens: total_tokens)
    }
  }
  let model: String?
  let choices: [Choice]?
  let usage: Usage?
  let error: Failure?

  func result(defaultModel: String) throws -> AIResponse {
    if let failure = error ?? choices?.first?.error {
      throw ClassificationError(status: failure.code)
    }
    guard let choice = choices?.first, choice.finish_reason == "stop",
      let content = choice.message?.content,
      !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw ClassificationError.incompleteResponse }
    guard choices?.count == 1 else { throw ClassificationError.invalidResponse }
    return AIResponse(
      content: content, provider: "OpenRouter", model: model ?? defaultModel,
      usage: usage?.tokens, costUSD: usage?.cost)
  }
}

extension ClassificationError {
  init(status: Int) {
    switch status {
    case 401: self = .invalidAPIKey
    case 402: self = .insufficientFunds
    case 408, 504: self = .timeout
    case 429: self = .rateLimited
    default: self = .providerError(status: status)
    }
  }
}
