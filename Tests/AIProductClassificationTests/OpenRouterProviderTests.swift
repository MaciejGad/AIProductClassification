import Foundation
import Testing

@testable import AIProductClassification

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

@Test(arguments: [true, false])
func wireFormat(binary: Bool) async throws {
  let client = MockHTTPClient()
  let config = OpenRouterConfiguration(
    apiKey: "dummy", model: "custom", endpoint: sampleURL,
    timeout: 12, maxOutputTokens: 32, temperature: nil, maxImageBytes: 3)
  let image: ProductImage =
    binary ? .data(Data([1, 2, 3]), mimeType: "image/png") : .url(sampleURL)
  _ = try await client.classifier(config).classify(input(image: image))
  let request = try #require(await client.requests.first)
  #expect(request.url == sampleURL)
  #expect(request.httpMethod == "POST")
  #expect(request.timeoutInterval == 12)
  #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer dummy")
  typealias Object = [String: Any]
  let body = try #require(JSONSerialization.jsonObject(with: request.httpBody!) as? Object)
  #expect(body["model"] as? String == "custom")
  #expect(body["temperature"] == nil)
  #expect(body["max_tokens"] as? Int == 32)
  #expect((body["provider"] as? [String: Bool])?["require_parameters"] == true)
  let messages = try #require(body["messages"] as? [Object])
  #expect(messages.map { $0["role"] as? String } == ["system", "user"])
  let colors = YarnColor.allCases.map(\.rawValue)
  #expect((messages[0]["content"] as? String)?.contains(colors.joined(separator: ", ")) == true)
  let parts = try #require(messages[1]["content"] as? [Object])
  #expect((parts[0]["text"] as? String)?.contains("Szary marmur") == true)
  #expect(parts[1]["type"] as? String == "image_url")
  let url = (parts[1]["image_url"] as? [String: String])?["url"]
  #expect(url == (binary ? "data:image/png;base64,AQID" : sampleURL.absoluteString))
  let format = try #require(body["response_format"] as? Object)
  #expect(format["type"] as? String == "json_schema")
  let wrapper = try #require(format["json_schema"] as? Object)
  #expect(wrapper["strict"] as? Bool == true)
  let schema = try #require(wrapper["schema"] as? Object)
  #expect(schema["type"] as? String == "object")
  #expect(schema["required"] as? [String] == ["color"])
  #expect(schema["additionalProperties"] as? Bool == false)
  let field = try #require((schema["properties"] as? [String: Object])?["color"])
  #expect(field["type"] as? String == "string")
  #expect(field["enum"] as? [String] == colors)
  #expect(colors.count == 17)
}

@Test func metadata() async throws {
  let client = MockHTTPClient([
    reply(usage: #"{"prompt_tokens":12,"completion_tokens":3,"total_tokens":15,"cost":0.000123}"#),
    reply(), reply(usage: #"{"cost":0}"#),
  ])
  let classifier = client.classifier()
  let result = try await classifier.classify(input())
  #expect(result.usage == TokenUsage(inputTokens: 12, outputTokens: 3, totalTokens: 15))
  #expect(result.costUSD == Decimal(string: "0.000123"))
  #expect(result.model == "actual")
  #expect(result.provider == "OpenRouter")
  #expect(result.promptVersion == "1.0.0")
  let missing = try await classifier.classify(input())
  #expect(missing.usage == nil)
  #expect(missing.costUSD == nil)
  #expect(try await classifier.classify(input()).costUSD == 0)
}

@Test func invalidInputs() async {
  let client = MockHTTPClient()
  let classifier = client.classifier(.init(apiKey: "test", maxImageBytes: 1))
  let images: [ProductImage] = [
    .data(Data(), mimeType: "image/png"), .data(Data([1]), mimeType: "text/plain"),
    .data(Data([1, 2]), mimeType: "image/png"), .url(URL(fileURLWithPath: "/tmp/image")),
  ]
  for image in images {
    await #expect(throws: ClassificationError.invalidImage) {
      try await classifier.classify(input(image: image))
    }
  }
  await #expect(throws: ClassificationError.invalidConfiguration) {
    try await client.classifier(.init(apiKey: "test", maxConcurrentRequests: 0)).classify(input())
  }
  await #expect(throws: ClassificationError.invalidAPIKey) {
    try await client.classifier(.init(apiKey: "")).classify(input())
  }
  #expect(await client.requests.isEmpty)
}

@Test func redaction() async throws {
  let secret = UUID().uuidString
  let config = OpenRouterConfiguration(apiKey: secret)
  let client = MockHTTPClient([.init(status: 401, body: Data(secret.utf8))])
  var output = ""
  dump(config, to: &output)
  #expect(!output.contains(secret))
  #expect(!String(reflecting: config).contains(secret))
  do {
    _ = try await client.classifier(config).classify(input())
    Issue.record("Expected failure")
  } catch {
    #expect(!String(reflecting: error).contains(secret))
  }
  let body = try #require(await client.requests.first?.httpBody)
  #expect(body.range(of: Data(secret.utf8)) == nil)
}

@Test func defaultRequest() async throws {
  let client = MockHTTPClient()
  _ = try await client.classifier().classify(input())
  let request = try #require(await client.requests.first)
  #expect(request.url?.absoluteString == "https://openrouter.ai/api/v1/chat/completions")
  #expect(request.timeoutInterval == 30)
  let data = try #require(request.httpBody)
  let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
  #expect(body["model"] as? String == "qwen/qwen3-vl-30b-a3b-instruct")
  #expect(body["temperature"] as? Double == 0)
  #expect(body["max_tokens"] as? Int == 64)
}
