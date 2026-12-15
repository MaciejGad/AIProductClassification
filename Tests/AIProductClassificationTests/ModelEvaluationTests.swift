import AIProductClassification
import Foundation
import Testing

private struct Sample: Decodable {
  let name: String
  let description: String
  let expected: YarnColor
  let image: String

  static func load() throws -> [Sample] {
    let url = try #require(
      Bundle.module.url(forResource: "cases", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode([Sample].self, from: Data(contentsOf: url))
  }

  func product() throws -> YarnClassificationInput {
    let url = try #require(
      Bundle.module.url(forResource: image, withExtension: nil, subdirectory: "Fixtures"))
    return YarnClassificationInput(
      name: name, description: description,
      image: .data(try Data(contentsOf: url), mimeType: "image/png"))
  }
}

@Test func evaluationFixtures() throws {
  let samples = try Sample.load()
  #expect(samples.count >= 11)
  #expect(samples.first?.expected == .gray)
  for sample in samples {
    guard case .data(let data, _) = try sample.product().image else {
      throw ClassificationError.invalidImage
    }
    #expect(data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]))
  }
}

private let environment = ProcessInfo.processInfo.environment

@Test(
  .enabled(
    if: environment["RUN_OPENROUTER_TESTS"] == "1"
      && !(environment["OPENROUTER_API_KEY"] ?? "").isEmpty))
func liveOpenRouterEvaluation() async throws {
  guard environment["RUN_OPENROUTER_TESTS"] == "1",
    let key = environment["OPENROUTER_API_KEY"], !key.isEmpty
  else { return }
  let model = environment["OPENROUTER_MODEL"] ?? OpenRouterConfiguration(apiKey: key).model
  let provider = OpenRouterProvider(configuration: .init(apiKey: key, model: model, maxRetries: 0))
  let classifier = YarnColorClassifier(provider: provider)
  let samples = try Sample.load()
  var results: [YarnClassificationResult] = []
  var correct = 0
  for sample in samples {
    try Task.checkCancellation()
    let input = try sample.product()
    do {
      let result = try await classifier.classify(input)
      results.append(result)
      if result.color == sample.expected { correct += 1 }
      print(
        "\(sample.image) \(result.model) prompt \(result.promptVersion) \(result.color.rawValue) / \(sample.expected.rawValue)"
      )
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      Issue.record("Błąd klasyfikacji \(sample.image) \(error)")
      break
    }
  }

  guard !results.isEmpty else { return }
  let count = results.count
  let duration = results.reduce(Duration.zero) { $0 + $1.duration }
  print(
    "Odpowiedzi \(count)/\(samples.count), trafność \(100 * Double(correct) / Double(count))%, średni czas \(duration / count)"
  )
  let usage = results.compactMap(\.usage)
  print(
    "Tokeny dla \(usage.count)/\(count) odpowiedzi, wejście \(usage.reduce(0) { $0 + $1.inputTokens }), wyjście \(usage.reduce(0) { $0 + $1.outputTokens }), razem \(usage.reduce(0) { $0 + $1.totalTokens })"
  )
  let costs = results.compactMap(\.costUSD)
  if costs.count == samples.count {
    let total = costs.reduce(Decimal.zero, +)
    print("Koszt USD \(total), średnio \(total / Decimal(count))")
  } else {
    print("Niepełne dane o kosztach (\(costs.count)/\(samples.count)).")
  }
}
