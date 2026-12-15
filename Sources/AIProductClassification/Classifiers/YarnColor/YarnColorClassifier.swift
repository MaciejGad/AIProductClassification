import Foundation

public struct YarnColorClassifier: Sendable {
  private let provider: any AIProvider

  public init(provider: any AIProvider) { self.provider = provider }

  public func classify(_ input: YarnClassificationInput) async throws -> YarnClassificationResult {
    try Task.checkCancellation()
    let start = ContinuousClock.now
    let response = try await provider.complete(YarnColorPrompt.request(input))
    try Task.checkCancellation()
    guard
      let fields = try? JSONDecoder().decode(
        [String: String].self, from: Data(response.content.utf8))
    else {
      throw ClassificationError.invalidResponse
    }
    guard let value = fields["color"] else { throw ClassificationError.incompleteResponse }
    guard fields.count == 1 else { throw ClassificationError.invalidResponse }
    guard let color = YarnColor(rawValue: value) else {
      throw ClassificationError.unsupportedCategory
    }
    // JSONDecoder collapses duplicate keys. A valid single color object has no commas.
    guard !response.content.contains(",") else { throw ClassificationError.invalidResponse }
    return YarnClassificationResult(
      color: color, provider: response.provider, model: response.model,
      promptVersion: YarnColorPrompt.version, usage: response.usage,
      costUSD: response.costUSD, duration: start.duration(to: .now))
  }

  /// One result per input, in input order. Unstarted items receive CancellationError.
  public func classify(_ inputs: [YarnClassificationInput]) async -> [Result<
    YarnClassificationResult, Error
  >] {
    typealias Outcome = Result<YarnClassificationResult, Error>
    return await withTaskGroup(of: (Int, Outcome).self) { group in
      var results = [Outcome](repeating: .failure(CancellationError()), count: inputs.count)
      let limit = max(1, provider.maxConcurrentRequests)
      for index in inputs.indices {
        if index >= limit, let (completed, outcome) = await group.next() {
          results[completed] = outcome
        }
        guard !Task.isCancelled else { break }
        group.addTask { await classifyItem(inputs[index], index: index) }
      }
      for await (index, outcome) in group {
        results[index] = outcome
      }
      return results
    }
  }

  private func classifyItem(_ input: YarnClassificationInput, index: Int) async -> (
    Int, Result<YarnClassificationResult, Error>
  ) {
    do { return (index, .success(try await classify(input))) } catch {
      return (index, .failure(error))
    }
  }
}
