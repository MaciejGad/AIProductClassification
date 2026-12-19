import Foundation
import Testing

@testable import AIProductClassification

private struct DetailsSample: Decodable {
  let description: String
  let composition: YarnComposition
  let lengthMeters: Int

  static func load() throws -> [DetailsSample] {
    let url = try #require(
      Bundle.module.url(forResource: "details", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode([DetailsSample].self, from: Data(contentsOf: url))
  }
}

private func details(_ client: MockHTTPClient) -> YarnDetailsClassifier {
  .init(
    provider: OpenRouterProvider(
      configuration: .init(apiKey: "test", maxRetries: 0), httpClient: client))
}

private func answer(_ composition: String, _ length: String) -> HTTPResponse {
  reply(#"{"composition":\#(composition),"length_meters":\#(length)}"#)
}

@Test func compositionCategories() {
  #expect(
    YarnComposition.allCases.map(\.rawValue) == [
      "akryl i mieszanki", "alpaka", "angora", "bambus i mieszanki", "bawełna i mieszanki",
      "jedwab i mieszanki", "kaszmir", "len i mieszanki", "moher", "poliester",
      "wełna i mieszanki", "inny",
    ])
}

@Test(arguments: YarnComposition.allCases)
func detailsResult(_ composition: YarnComposition) async throws {
  let client = MockHTTPClient([answer("\"\(composition.rawValue)\"", "205")])
  let result = try await details(client).classify(description: "Długość: 205 m")
  #expect(result.composition == composition)
  #expect(result.lengthMeters == 205)
  #expect(result.promptVersion == YarnDetailsPrompt.version)
}

@Test func detailsMissingFromDescription() async throws {
  let result = try await details(MockHTTPClient([answer("null", "null")]))
    .classify(description: "Miękka włóczka")
  #expect(result.composition == nil)
  #expect(result.lengthMeters == nil)
}

@Test func invalidDetails() async {
  let cases: [(HTTPResponse, ClassificationError)] = [
    (answer(#""lyocell""#, "375"), .unsupportedCategory),
    (answer(#""moher""#, "0"), .invalidResponse),
    (answer(#""moher""#, "-5"), .invalidResponse),
    (answer(#""moher""#, "210.5"), .invalidResponse),
    (answer(#""moher""#, #""210""#), .invalidResponse),
    (reply(#"{"composition":"moher","length_meters":210,"extra":1}"#), .invalidResponse),
    (reply(#"{"composition":"moher","length_meters":210,"length_meters":5}"#), .invalidResponse),
    (reply(#"{"composition":"moher"}"#), .incompleteResponse),
    (reply(#"{"length_meters":210}"#), .incompleteResponse),
    (reply("moher, 210"), .invalidResponse),
  ]
  for (response, error) in cases {
    await #expect(throws: error) {
      try await details(MockHTTPClient([response])).classify(description: "Opis")
    }
  }
}

@Test func emptyDescriptionSendsNothing() async {
  let client = MockHTTPClient()
  await #expect(throws: ClassificationError.emptyDescription) {
    try await details(client).classify(description: "<p>&nbsp;</p>")
  }
  #expect(await client.requests.isEmpty)
}

@Test func detailsRequest() async throws {
  let client = MockHTTPClient([answer(#""moher""#, "210")])
  _ = try await details(client).classify(
    description: "<p>POCZATEK</p><p>\(String(repeating: "tekst ", count: 300))</p><p>Skład: moher</p>")
  let data = try #require(await client.requests.first?.httpBody)
  let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
  let messages = try #require(body["messages"] as? [[String: Any]])
  let parts = try #require(messages.last?["content"] as? [[String: Any]])
  #expect(parts.count == 1)
  let text = try #require(parts.first?["text"] as? String)
  #expect(text.contains("Skład: moher"))
  #expect(!text.contains("POCZATEK"))

  let format = try #require(body["response_format"] as? [String: Any])
  let wrapper = try #require(format["json_schema"] as? [String: Any])
  #expect(wrapper["name"] as? String == "yarn_details")
  let schema = try #require(wrapper["schema"] as? [String: Any])
  #expect(schema["required"] as? [String] == ["composition", "length_meters"])
  #expect(schema["additionalProperties"] as? Bool == false)
  let properties = try #require(schema["properties"] as? [String: [String: Any]])
  #expect(properties["length_meters"]?["type"] as? [String] == ["integer", "null"])
  let values = try #require(properties["composition"]?["enum"] as? [Any])
  #expect(values.compactMap { $0 as? String } == YarnComposition.allCases.map(\.rawValue))
  #expect(values.last is NSNull)
}

@Test func finalFragmentKeepsWholeWords() {
  let limit = YarnDetailsPrompt.maxFragmentLength
  #expect(YarnDetailsPrompt.finalFragment(of: "<p>Skład: len</p>") == "Skład: len")
  let tail = String(repeating: "a", count: limit - 4)
  #expect(YarnDetailsPrompt.finalFragment(of: "x 1205 \(tail)") == tail)
  #expect(YarnDetailsPrompt.finalFragment(of: "x 205 \(tail)") == "205 \(tail)")
}

@Test func detailsFixtures() throws {
  let samples = try DetailsSample.load()
  #expect(samples.count == 5)
  for sample in samples {
    let fragment = YarnDetailsPrompt.finalFragment(of: sample.description)
    #expect(fragment.contains("Skład:"))
    #expect(fragment.contains("\(sample.lengthMeters) m"))
  }
}

private let environment = ProcessInfo.processInfo.environment

// The name starts with liveOpenRouterEvaluation so that the CI --skip filter covers it.
@Test(
  .enabled(
    if: environment["RUN_OPENROUTER_DETAILS_TESTS"] == "1"
      && !(environment["OPENROUTER_API_KEY"] ?? "").isEmpty))
func liveOpenRouterEvaluationDetails() async throws {
  let key = try #require(environment["OPENROUTER_API_KEY"])
  let model = environment["OPENROUTER_MODEL"] ?? OpenRouterConfiguration(apiKey: key).model
  let classifier = YarnDetailsClassifier(
    provider: OpenRouterProvider(configuration: .init(apiKey: key, model: model, maxRetries: 0)))
  for sample in try DetailsSample.load() {
    let result = try await classifier.classify(description: sample.description)
    print(
      "\(result.model) prompt \(result.promptVersion) \(result.composition?.rawValue ?? "brak") / \(sample.composition.rawValue), \(result.lengthMeters.map(String.init) ?? "brak") / \(sample.lengthMeters) m, koszt \(result.costUSD.map { "\($0) USD" } ?? "brak danych")"
    )
    #expect(result.composition == sample.composition)
    #expect(result.lengthMeters == sample.lengthMeters)
  }
}
