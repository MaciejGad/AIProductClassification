import AIProductClassification
import Foundation
import Testing

@testable import YarnColorCLI

struct YarnColorCLITests {
  let options = [
    "--name", "Drops Saga 04 grey whisper", "--description", "Jasny szary melanż", "--image",
  ]
  let environment = ["OPENROUTER_API_KEY": "test-key", "OPENROUTER_MODEL": "from-env"]

  @Test func localImageAndReport() async throws {
    let url = try #require(
      Bundle.module.url(forResource: "saga", withExtension: "png", subdirectory: "Fixtures"))
    let client = MockHTTPClient([
      reply(usage: #"{"prompt_tokens":12,"completion_tokens":3,"total_tokens":15,"cost":0.000123}"#)
    ])
    let output = try await YarnColorCLI.run(
      arguments: options + [url.path, "--model", "custom"], environment: environment, client: client
    )
    #expect(output.contains("Kolor: szary"))
    #expect(output.contains("Koszt: 0.000123 USD"))
    #expect(output.contains("Czas: "))
    #expect(output.contains("Tokeny: 15 (wejście 12, wyjście 3)"))
    #expect(output.contains("Model: actual"))
    #expect(!output.contains("test-key"))
    let data = try #require(await client.requests.first?.httpBody)
    let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(body["model"] as? String == "custom")
    let messages = try #require(body["messages"] as? [[String: Any]])
    let parts = try #require(messages.last?["content"] as? [[String: Any]])
    let image = try #require(parts.last?["image_url"] as? [String: String])
    let bytes = try Data(contentsOf: url)
    #expect(image["url"] == "data:image/png;base64," + bytes.base64EncodedString())
  }

  @Test func remoteImageWithoutMetadata() async throws {
    let client = MockHTTPClient()
    let output = try await YarnColorCLI.run(
      arguments: options + [sampleURL.absoluteString], environment: environment, client: client)
    #expect(output.contains("Koszt: brak danych"))
    #expect(output.contains("Tokeny: brak danych"))
    let data = try #require(await client.requests.first?.httpBody)
    let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(body["model"] as? String == "from-env")
    let messages = try #require(body["messages"] as? [[String: Any]])
    let parts = try #require(messages.last?["content"] as? [[String: Any]])
    #expect((parts.last?["image_url"] as? [String: String])?["url"] == sampleURL.absoluteString)
  }

  @Test func helpAndInvalidInputsAreOffline() async throws {
    let client = MockHTTPClient()
    let help = try await YarnColorCLI.run(arguments: ["--help"], environment: [:], client: client)
    #expect(help.contains("OPENROUTER_API_KEY"))
    let valid = options + [sampleURL.absoluteString]
    await #expect(throws: YarnColorCLI.InputError.key) {
      try await YarnColorCLI.run(arguments: valid, environment: [:], client: client)
    }
    for args in [[], options, valid + ["--unknown", "value"], valid + ["--name", "again"]] {
      await #expect(throws: YarnColorCLI.InputError.arguments) {
        try await YarnColorCLI.run(arguments: args, environment: environment, client: client)
      }
    }
    await #expect(throws: YarnColorCLI.InputError.file) {
      try await YarnColorCLI.run(
        arguments: options + [UUID().uuidString], environment: environment, client: client)
    }
    #expect(await client.requests.isEmpty)
  }

  @Test func fileValidation() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("test \(UUID()).jpg")
    defer { try? FileManager.default.removeItem(at: url) }
    try Data("invalid".utf8).write(to: url)
    #expect(throws: YarnColorCLI.InputError.format) {
      try YarnColorCLI.loadImage(url.path, limit: 10)
    }
    let bytes = Data([0xff, 0xd8, 0xff, 0xe0])
    try bytes.write(to: url)
    #expect(throws: YarnColorCLI.InputError.size) { try YarnColorCLI.loadImage(url.path, limit: 3) }
    guard case .data(let data, let mime) = try YarnColorCLI.loadImage(url.path, limit: 4) else {
      Issue.record("Oczekiwano danych JPEG")
      return
    }
    #expect(mime == "image/jpeg")
    #expect(data == bytes)
  }

  @Test func noRetryOrSecretInError() async {
    let client = MockHTTPClient([.init(status: 429, body: Data("test-key".utf8)), reply()])
    do {
      _ = try await YarnColorCLI.run(
        arguments: options + [sampleURL.absoluteString], environment: environment, client: client)
      Issue.record("Oczekiwano błędu limitu zapytań")
    } catch {
      #expect(error as? ClassificationError == .rateLimited)
      #expect(!YarnColorCLI.message(for: error).contains("test-key"))
    }
    #expect(await client.requests.count == 1)
  }
}
