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

private struct EvaluationPlan {
  let samples: [Sample]
  let pause: Duration
  let config: OpenRouterConfiguration

  enum InvalidOption: Error {
    case OPENROUTER_START_AT, OPENROUTER_DELAY_SECONDS, OPENROUTER_MAX_RETRIES
  }

  init(key: String, environment: [String: String]) throws {
    let all = try Sample.load()
    if let start = environment["OPENROUTER_START_AT"] {
      guard let index = all.firstIndex(where: { $0.image == start }) else {
        throw InvalidOption.OPENROUTER_START_AT
      }
      samples = Array(all[index...])
    } else {
      samples = all
    }
    guard let seconds = Int(environment["OPENROUTER_DELAY_SECONDS"] ?? "0"),
      (0...3600).contains(seconds)
    else { throw InvalidOption.OPENROUTER_DELAY_SECONDS }
    pause = .seconds(seconds)
    guard let retries = Int(environment["OPENROUTER_MAX_RETRIES"] ?? "0"),
      (0...3).contains(retries)
    else { throw InvalidOption.OPENROUTER_MAX_RETRIES }
    let model = environment["OPENROUTER_MODEL"] ?? OpenRouterConfiguration(apiKey: key).model
    config = .init(apiKey: key, model: model, maxRetries: retries)
  }
}

private func costSummary(_ costs: [Decimal?]) -> String {
  let known = costs.compactMap { $0 }
  guard !known.isEmpty else { return "Brak danych o kosztach." }
  let total = known.reduce(Decimal.zero, +)
  return
    "Koszt dla \(known.count)/\(costs.count) odpowiedzi: \(total) USD, średnio \(total / Decimal(known.count)) USD"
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
  let plan = try EvaluationPlan(key: key, environment: environment)
  let classifier = YarnColorClassifier(provider: OpenRouterProvider(configuration: plan.config))
  let samples = plan.samples
  print(
    "Wybrano \(samples.count) przypadków, maksymalnie \(samples.count * (1 + plan.config.maxRetries)) prób HTTP."
  )
  var results: [YarnClassificationResult] = []
  var correct = 0
  for (index, sample) in samples.enumerated() {
    try Task.checkCancellation()
    if index > 0 && plan.pause > .zero { try await Task.sleep(for: plan.pause) }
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
      if error as? ClassificationError == .rateLimited {
        print(
          "Limit zapytań (429). Odczekaj przed wznowieniem. Możesz zwiększyć OPENROUTER_DELAY_SECONDS."
        )
      }
      Issue.record(
        "Błąd klasyfikacji \(sample.image) \(error). Aby wznowić, ustaw OPENROUTER_START_AT=\(sample.image)"
      )
      break
    }
  }

  guard !results.isEmpty else { return }
  let count = results.count
  let duration = results.reduce(Duration.zero) { $0 + $1.duration }
  print(
    "Odpowiedzi \(count)/\(samples.count), trafność \(correct)/\(count) (\(100 * Double(correct) / Double(count))%), średni czas \(duration / count)"
  )
  let usage = results.compactMap(\.usage)
  print(
    "Tokeny dla \(usage.count)/\(count) odpowiedzi, wejście \(usage.reduce(0) { $0 + $1.inputTokens }), wyjście \(usage.reduce(0) { $0 + $1.outputTokens }), razem \(usage.reduce(0) { $0 + $1.totalTokens })"
  )
  print(costSummary(results.map(\.costUSD)))
}

@Test func resumeEvaluationAfterRateLimit() async throws {
  let plan = try EvaluationPlan(
    key: "test",
    environment: [
      "OPENROUTER_START_AT": "wine.png", "OPENROUTER_DELAY_SECONDS": "10",
      "OPENROUTER_MAX_RETRIES": "1",
    ])
  #expect(
    plan.samples.map(\.image) == ["wine.png", "mustard.png", "gold.png", "silver.png", "dawn.png"])
  #expect(plan.pause == .seconds(10))
  let client = MockHTTPClient([
    .init(status: 429, body: Data(), retryAfter: "30"),
    reply(#"{"color":"czerwony"}"#),
  ])
  let wine = try #require(plan.samples.first)
  let result = try await client.classifier(plan.config).classify(wine.product())
  #expect(result.color == wine.expected)
  #expect(await client.delays == [.seconds(30)])
  #expect(await client.requests.count == 2)
}

@Test func evaluationDefaultsAndInvalidOptions() throws {
  let plan = try EvaluationPlan(key: "test", environment: [:])
  #expect(plan.config.maxRetries == 0)
  #expect(plan.pause == .zero)
  #expect(plan.samples.first?.image == "saga.png")
  for option in [
    ["OPENROUTER_START_AT": "missing.png"], ["OPENROUTER_DELAY_SECONDS": "-1"],
    ["OPENROUTER_MAX_RETRIES": "4"],
  ] {
    #expect(throws: EvaluationPlan.InvalidOption.self) {
      try EvaluationPlan(key: "test", environment: option)
    }
  }
}

@Test func partialEvaluationCosts() {
  let costs: [Decimal?] = Array(repeating: Decimal(1) / 1000, count: 6)
  #expect(costSummary(costs) == "Koszt dla 6/6 odpowiedzi: 0.006 USD, średnio 0.001 USD")
  #expect(costSummary([0, nil]).contains("1/2 odpowiedzi: 0 USD"))
  #expect(costSummary([nil]) == "Brak danych o kosztach.")
}
