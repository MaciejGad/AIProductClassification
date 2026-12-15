import AIProductClassification
import Foundation

@main
struct YarnColorCLI {
  static let help = """
    swift run YarnColorCLI --name "Nazwa" --description "Opis" --image "Plik lub URL" [--model ID]

    --image   Plik JPEG, PNG, GIF lub WebP do 10 MiB albo publiczny URL HTTP(S).
    --model   Zastępuje OPENROUTER_MODEL i domyślny model biblioteki.
    -h, --help   Wyświetla tę pomoc bez wysyłania danych.

    Ustaw OPENROUTER_API_KEY w środowisku. Klasyfikacja wysyła nazwę, opis i zdjęcie
    lub adres URL do OpenRouter. Jedno wywołanie może naliczyć opłatę. Bez ponowień.
    """

  static func main() async {
    do {
      let output = try await run(
        arguments: Array(CommandLine.arguments.dropFirst()),
        environment: ProcessInfo.processInfo.environment, client: URLSessionHTTPClient())
      print(output)
    } catch {
      FileHandle.standardError.write(Data("Błąd: \(message(for: error))\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  static func run(arguments: [String], environment: [String: String], client: any HTTPClient)
    async throws -> String
  {
    if arguments.contains("--help") || arguments.contains("-h") { return help }
    var options: [String: String] = [:]
    var args = arguments.makeIterator()
    while let option = args.next() {
      guard ["--name", "--description", "--image", "--model"].contains(option),
        options[option] == nil, let value = args.next(), !value.hasPrefix("--"),
        option == "--description" || !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { throw InputError.arguments }
      options[option] = value
    }
    guard let name = options["--name"], let description = options["--description"],
      let path = options["--image"]
    else { throw InputError.arguments }
    guard let key = environment["OPENROUTER_API_KEY"], !key.isEmpty else { throw InputError.key }

    let config: OpenRouterConfiguration
    if let model = options["--model"] ?? environment["OPENROUTER_MODEL"] {
      config = .init(apiKey: key, model: model, maxRetries: 0)
    } else {
      config = .init(apiKey: key, maxRetries: 0)
    }
    let image = try loadImage(path, limit: config.maxImageBytes)
    let provider = OpenRouterProvider(configuration: config, httpClient: client)
    let result = try await YarnColorClassifier(provider: provider).classify(
      .init(name: name, description: description, image: image))

    let tokens =
      result.usage.map {
        "\($0.totalTokens) (wejście \($0.inputTokens), wyjście \($0.outputTokens))"
      } ?? "brak danych"
    let cost = result.costUSD.map { "\($0) USD" } ?? "brak danych"
    return """
      Kolor: \(result.color.rawValue)
      Koszt: \(cost)
      Czas: \(result.duration)
      Tokeny: \(tokens)
      Model: \(result.model)
      """
  }

  enum InputError: Error { case arguments, key, file, size, format }

  static func loadImage(_ path: String, limit: Int) throws -> ProductImage {
    if path.lowercased().hasPrefix("http://") || path.lowercased().hasPrefix("https://") {
      guard let url = URL(string: path) else { throw ClassificationError.invalidImage }
      return .url(url)
    }

    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
      let file = try? FileHandle(forReadingFrom: url)
    else { throw InputError.file }
    defer { try? file.close() }
    guard let data = try? file.read(upToCount: limit + 1) else { throw InputError.file }
    guard data.count <= limit else { throw InputError.size }

    // Detect the file format from the bytes, even if the extension is wrong.
    let mime: String
    if data.starts(with: [0xff, 0xd8, 0xff]) {
      mime = "image/jpeg"
    } else if data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) {
      mime = "image/png"
    } else if data.starts(with: "GIF87a".utf8) || data.starts(with: "GIF89a".utf8) {
      mime = "image/gif"
    } else if data.starts(with: "RIFF".utf8) && data.dropFirst(8).starts(with: "WEBP".utf8) {
      mime = "image/webp"
    } else {
      throw InputError.format
    }
    return .data(data, mimeType: mime)
  }

  static func message(for error: Error) -> String {
    switch error {
    case InputError.arguments: "Sprawdź wymagane argumenty i ich wartości.\n\(help)"
    case InputError.key: "Ustaw zmienną środowiskową OPENROUTER_API_KEY."
    case InputError.file: "Nie można odczytać zdjęcia. Sprawdź ścieżkę i uprawnienia."
    case InputError.size: "Zdjęcie przekracza limit 10 MiB."
    case InputError.format: "Nie rozpoznano formatu zdjęcia. Użyj JPEG, PNG, WebP lub GIF."
    case ClassificationError.invalidConfiguration: "Sprawdź konfigurację modelu."
    case ClassificationError.invalidAPIKey: "Nieprawidłowy klucz OpenRouter."
    case ClassificationError.insufficientFunds: "Brak środków na koncie OpenRouter."
    case ClassificationError.rateLimited: "Przekroczono limit zapytań OpenRouter."
    case ClassificationError.timeout: "Przekroczono czas oczekiwania na odpowiedź."
    case ClassificationError.networkError: "Błąd połączenia z OpenRouter."
    case ClassificationError.invalidImage: "Nieprawidłowe zdjęcie lub URL."
    case ClassificationError.providerError(let status): "OpenRouter zwrócił kod \(status)."
    case ClassificationError.invalidResponse: "Niepoprawna odpowiedź modelu."
    case ClassificationError.unsupportedCategory: "Model zwrócił kolor spoza listy."
    case ClassificationError.incompleteResponse: "Niekompletna odpowiedź modelu."
    default: "Nie udało się sklasyfikować produktu."
    }
  }
}
