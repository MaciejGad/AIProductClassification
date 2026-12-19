import Foundation

/// Reads the composition category and skein length from the end of a product description.
public struct YarnDetailsClassifier: Sendable {
  private let provider: any AIProvider

  public init(provider: any AIProvider) { self.provider = provider }

  public func classify(description: String) async throws -> YarnDetailsResult {
    try Task.checkCancellation()
    let start = ContinuousClock.now
    let fragment = YarnDetailsPrompt.finalFragment(of: description)
    guard !fragment.isEmpty else { throw ClassificationError.emptyDescription }
    let response = try await provider.complete(YarnDetailsPrompt.request(fragment: fragment))
    try Task.checkCancellation()
    let answer = try Self.decode(response.content)
    return YarnDetailsResult(
      composition: answer.composition, lengthMeters: answer.length,
      provider: response.provider, model: response.model,
      promptVersion: YarnDetailsPrompt.version, usage: response.usage,
      costUSD: response.costUSD, duration: start.duration(to: .now))
  }

  private static func decode(_ content: String) throws -> (
    composition: YarnComposition?, length: Int?
  ) {
    let answer: YarnDetailsAnswer
    do {
      answer = try JSONDecoder().decode(YarnDetailsAnswer.self, from: Data(content.utf8))
    } catch DecodingError.keyNotFound {
      throw ClassificationError.incompleteResponse
    } catch {
      throw ClassificationError.invalidResponse
    }
    let composition = try answer.composition.map {
      guard let value = YarnComposition(rawValue: $0) else {
        throw ClassificationError.unsupportedCategory
      }
      return value
    }
    // Both keys are present and no valid value has a comma, so a second comma means
    // an extra or duplicate key.
    guard content.filter({ $0 == "," }).count == 1, answer.length.map({ $0 > 0 }) ?? true
    else { throw ClassificationError.invalidResponse }
    return (composition, answer.length)
  }
}

private struct YarnDetailsAnswer: Decodable {
  let composition: String?
  let length: Int?

  enum CodingKeys: String, CodingKey {
    case composition
    case length = "length_meters"
  }

  init(from decoder: any Decoder) throws {
    // Unlike decodeIfPresent, this rejects a missing key and accepts an explicit null.
    let values = try decoder.container(keyedBy: CodingKeys.self)
    composition = try values.decode(String?.self, forKey: .composition)
    length = try values.decode(Int?.self, forKey: .length)
  }
}
