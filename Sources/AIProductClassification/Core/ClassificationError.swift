public enum ClassificationError: Error, Equatable, Sendable {
  case invalidConfiguration
  case invalidAPIKey
  case insufficientFunds
  case rateLimited
  case timeout
  case networkError
  case invalidImage
  case emptyDescription
  case providerError(status: Int)
  case invalidResponse
  case unsupportedCategory
  case incompleteResponse
}
