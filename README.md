# AIProductClassification

Pakiet Swift klasyfikuje kolor włóczki do jednej z 17 polskich kategorii na podstawie nazwy, opisu i obrazu. Każdy produkt trafia do osobnego zapytania multimodalnego w OpenRouter. Pakiet nie wymaga innych bibliotek, aplikacji, interfejsu graficznego ani lokalnego modelu.

Wymaga Swift 6, SwiftPM, Foundation i na Linuksie FoundationNetworking. Docelowe platformy to macOS 13+, iOS 16+ i Linux. Tryb języka Swift 6 włącza ścisłe sprawdzanie współbieżności.

## Instalacja

W manifeście aplikacji umieść zależność do sąsiedniego katalogu i dodaj produkt do swojego targetu.

```swift
dependencies: [
    .package(path: "../AIProductClassification")
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "AIProductClassification", package: "AIProductClassification")
    ])
]
```

W Xcode wybierz **File → Add Package Dependencies → Add Local** i wskaż katalog z Package.swift. Po opublikowaniu repozytorium i utworzeniu tagu można zastąpić zależność lokalną przez `.package(url: adresRepozytorium, from: "1.0.0")`.

## Pierwsze zapytanie

Zaloguj się do [OpenRouter](https://openrouter.ai/settings/keys), utwórz klucz API, ustaw limit wydatków i skopiuj klucz do bezpiecznego magazynu aplikacji. Sprawdź saldo przed pierwszym zapytaniem. Wywołania mogą być płatne.

```swift
import Foundation
import AIProductClassification

func classifySaga(apiKey: String, imageURL: URL) async throws {
    let provider = OpenRouterProvider(configuration: .init(apiKey: apiKey))
    let classifier = YarnColorClassifier(provider: provider)
    let result = try await classifier.classify(.init(
        name: "Drops Saga 04 grey whisper",
        description: "<p>Jasny szary melanż</p>",
        image: .url(imageURL)
    ))
    print(result.color.rawValue) // oczekiwane „szary”
    print(result.provider, result.model, result.promptVersion, result.duration)
    if let usage = result.usage {
        print(usage.inputTokens, usage.outputTokens, usage.totalTokens)
    }
    if let cost = result.costUSD { print(cost, "USD") }
}
```

Publiczny URL HTTP(S) jest przekazywany bez pobierania obrazu przez bibliotekę. Upewnij się, że serwer dostawcy ma do niego dostęp. Dla danych w pamięci użyj `.data(bytes, mimeType: "image/jpeg")`. Pakiet sprawdza deklarowany MIME (JPEG, PNG, WebP lub GIF), niepustą zawartość i liczbę bajtów przed kodowaniem Base64. Nie dekoduje pikseli ani nie sprawdza rozmiaru zdalnego pliku. Dostawca może mieć dodatkowe ograniczenia.

## Klasyfikacja partii

```swift
func batch(apiKey: String, url: URL, bytes: Data) async {
    let provider = OpenRouterProvider(configuration: .init(
        apiKey: apiKey, maxConcurrentRequests: 2
    ))
    let classifier = YarnColorClassifier(provider: provider)
    let products: [YarnClassificationInput] = [
        .init(name: "Saga", description: "Szary marmur", image: .url(url)),
        .init(name: "Ecru", description: "Kremowa", image: .data(bytes, mimeType: "image/png"))
    ]
    let outcomes = await classifier.classify(products)
    for (product, outcome) in zip(products, outcomes) {
        switch outcome {
        case .success(let result): print(product.name, result.color.rawValue)
        case .failure(is CancellationError): print(product.name, "anulowano")
        case .failure(ClassificationError.rateLimited): print(product.name, "limit zapytań")
        case .failure(let error): print(product.name, error)
        }
    }
}
```

Indeks wyniku odpowiada indeksowi produktu, również dla takich samych nazw. Anuluj zadanie nadrzędne przez `task.cancel()`. Otrzymasz zebrane wyniki i błędy anulowania dla niedokończonych pozycji. Pojedyncze wywołanie zgłasza `CancellationError`.

## Skład i długość włóczki

`YarnDetailsClassifier` odczytuje z opisu kategorię składu i długość nitki w motku. To osobne zapytanie tekstowe, bez nazwy i zdjęcia.

```swift
func readDetails(apiKey: String, description: String) async throws {
    let provider = OpenRouterProvider(configuration: .init(apiKey: apiKey))
    let result = try await YarnDetailsClassifier(provider: provider)
        .classify(description: description)
    print(result.composition?.rawValue ?? "brak składu w opisie") // np. „wełna i mieszanki”
    if let meters = result.lengthMeters { print(meters, "m") }     // np. 205
}
```

Do modelu trafia tylko końcowy fragment znormalizowanego opisu, najwyżej 1000 znaków, bo tam sklep podaje parametry. Kategorię wyznacza włókno o największym udziale, więc 75% moheru i 25% jedwabiu daje „moher”. `YarnComposition` zawiera 12 kategorii. „inny” oznacza podany skład spoza listy (np. lyocell), a nil brak informacji w opisie. Pusty opis zgłasza `emptyDescription` bez wysyłania zapytania.

## Konfiguracja OpenRouter

Parametry przekazuje się w `OpenRouterConfiguration`. Walidacja następuje przy wywołaniu dostawcy.

| Parametr | Domyślnie | Znaczenie |
|---|---|---|
| apiKey | wymagany | klucz Bearer |
| model | qwen/qwen3-vl-30b-a3b-instruct | identyfikator OpenRouter |
| endpoint | https://openrouter.ai/api/v1/chat/completions | zaufany endpoint HTTPS |
| timeout | 30 | sekundy dla URLRequest, osobno dla każdej próby |
| maxOutputTokens | 64 | limit odpowiedzi |
| temperature | 0 | podaj nil, aby pominąć parametr |
| maxRetries | 3 | ponowienia po pierwszej próbie, 0 wyłącza |
| maxConcurrentRequests | 5 | wspólny limit instancji dostawcy i jej kopii |
| maxImageBytes | 10 MiB | limit surowych danych binarnych |

Aby zmienić model, użyj `OpenRouterProvider(configuration: .init(apiKey: apiKey, model: modelID, temperature: nil))`. Sprawdź w [katalogu tras Qwen](https://openrouter.ai/api/v1/models/qwen/qwen3-vl-30b-a3b-instruct/endpoints) lub analogicznym adresie nowego modelu obsługę tekstu, [obrazów](https://openrouter.ai/docs/guides/overview/multimodal/overview), `response_format` i `structured_outputs`. Pakiet wysyła [ścisły JSON Schema](https://openrouter.ai/docs/guides/features/structured-outputs) i [require_parameters](https://openrouter.ai/docs/guides/routing/provider-selection). Jeśli zabraknie zgodnej trasy, zapytanie może zakończyć się błędem.

## Błędy i koszty

Przechwytuj `ClassificationError` w bloku do/catch. Błędy konfiguracji, klucza, salda i obrazu wymagają poprawy danych lub konta. Dla innych statusów dostępne są `rateLimited`, `timeout` i `providerError(status:)`. Problemy transportowe zwracają `networkError` lub `timeout`. Nieprawidłowy wynik daje `invalidResponse`, `incompleteResponse` albo `unsupportedCategory`. Kategoria „inny” jest pełnoprawną decyzją modelu.

Biblioteka ponawia HTTP 429, 500, 502, 503 oraz błędy DNS i ustanowienia połączenia. Czas rośnie wykładniczo z losowym rozrzutem, z uwzględnieniem Retry-After (sekundy lub data HTTP). Przy żądaniu odczekania ponad doby zwraca błąd bez ponowienia. Timeout i zerwane połączenie nie są ponawiane automatycznie. Ponowienie POST może spowodować dodatkowe opłaty. Anulowanie nie gwarantuje zatrzymania rozliczenia na serwerze.

`costUSD` odzwierciedla [usage.cost](https://openrouter.ai/docs/guides/guides/usage-accounting) końcowej odpowiedzi w kredytach OpenRouter odpowiadających USD. Nie obejmuje nieznanych kosztów poprzednich prób. Brak ceny daje nil, jawne zero pozostaje zerem. Niepełny zestaw liczników daje nil w `usage`. Sumując koszty, raportuj też liczbę brakujących wartości.

## Pojedyncze zdjęcie w terminalu

Na macOS i Linuksie możesz uruchomić `YarnColorCLI` z katalogu pakietu. Ustaw `OPENROUTER_API_KEY` w środowisku zgodnie z [instrukcją](testy_integracyjne.md). Każde uruchomienie klasyfikacji wysyła jedno potencjalnie płatne zapytanie do OpenRouter bez automatycznych ponowień.

```sh
swift run YarnColorCLI \
  --name "Drops Saga 04 grey whisper" \
  --description "Jasny szary melanż" \
  --image ~/Desktop/wloczka.jpg
```

Wszystkie trzy argumenty są wymagane. Wartość `--image` może być ścieżką do pliku JPEG, PNG, GIF lub WebP do 10 MiB albo publicznym URL HTTP(S). Dla ścieżki ze spacjami użyj np. `--image "$HOME/Desktop/moja włóczka.jpg"`. Flaga `--model ID` ma pierwszeństwo przed zmienną `OPENROUTER_MODEL` i domyślnym modelem biblioteki.

Program wypisuje kolor, koszt w USD, czas klasyfikacji, liczbę tokenów wejściowych, wyjściowych i łączną oraz identyfikator modelu. Jeśli serwis pominie koszt lub liczniki, zobaczysz „brak danych”. Błąd trafia na standardowe wyjście błędów i kończy program z kodem 1. Pomoc `swift run YarnColorCLI --help` działa bez klucza i bez połączenia z OpenRouter.

## Testy i porównanie modeli

```sh
swift build
swift test --skip liveOpenRouterEvaluation
```

Zwykłe `swift test` domyślnie pomija płatną ocenę. Aby świadomie ją uruchomić, przekaż `OPENROUTER_API_KEY` przez menedżer sekretów do środowiska procesu. Opcjonalnie ustaw `OPENROUTER_MODEL`, a następnie wykonaj wyłącznie dla planowanego pomiaru

```sh
RUN_OPENROUTER_TESTS=1 swift test --filter liveOpenRouterEvaluation
```

Domyślnie test wysyła kolejno do 11 płatnych zapytań bez ponowień. Po błędzie technicznym zatrzymuje serię i podaje plik do [wznowienia testu](testy_integracyjne.md#wznowienie-po-błędzie-429). Ustaw `OPENROUTER_START_AT=wine.png`, aby zacząć od tego pliku, lub `OPENROUTER_DELAY_SECONDS=10`, aby wprowadzić przerwy między produktami. Opcjonalne `OPENROUTER_MAX_RETRIES` (0–3) może zwiększyć koszt.

Raport obejmuje bieżące uruchomienie i podaje trafność wśród otrzymanych odpowiedzi, średni czas, tokeny oraz sumę i średnią dostępnych kosztów. Porównuj pełne serie na tych samych danych. [Zestaw testowy](Tests/AIProductClassificationTests/Fixtures/cases.json) zawiera syntetyczne próbki PNG. Przed oceną jakości dla sklepu zastąp próbki własnymi zdjęciami PNG i zweryfikuj etykiety, zwłaszcza dla turkusu. Testy offline sprawdzają działanie kodu, nie mierzą trafności modelu.

Skład i długość mają osobną ocenę na [5 przykładach opisów](Tests/AIProductClassificationTests/Fixtures/details.json). Test wysyła do 5 płatnych zapytań tekstowych bez ponowień i respektuje `OPENROUTER_MODEL`.

```sh
RUN_OPENROUTER_DETAILS_TESTS=1 swift test --filter liveOpenRouterEvaluationDetails
```

## Bezpieczeństwo

Nie umieszczaj współdzielonego klucza w aplikacji dystrybuowanej użytkownikom. Korzystaj z własnego serwera lub klucza dostarczonego przez użytkownika. Nie loguj żądań, nagłówków ani podpisanych URL. Klucz dostaje wskazany endpoint i wstrzyknięty klient HTTP, więc korzystaj tylko z zaufanych implementacji. Nazwa, znormalizowany opis i obraz lub jego URL trafiają do zewnętrznych usług. Przesyłaj tylko dane, które wolno udostępnić. Pakiet nie utrwala kluczy ani wyników.

Więcej w [opisie architektury](architecture.md).
