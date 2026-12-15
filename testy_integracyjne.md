# Testy integracyjne OpenRouter

Po krokach 1–3 wybierz pojedyncze zdjęcie albo pełną serię. Oba warianty wysyłają dane produktu do OpenRouter i mogą naliczyć opłaty.

## 1. Wygeneruj klucz API

1. Wejdź na [OpenRouter – API Keys](https://openrouter.ai/settings/keys).
2. Kliknij **Create API Key**.
3. Ustaw opcjonalny limit wydatków, np. 1 USD.
4. Skopiuj wygenerowany klucz.
5. Upewnij się, że masz dostępne środki na koncie.

## 2. Otwórz nową kartę terminala

Na Macu użyj `Cmd + T` i przejdź do katalogu projektu.

```bash
cd ~/Code/Magazynier/AIProductClassification
```

## 3. Wprowadź klucz API

W terminalu zsh wykonaj:

```bash
read -rs "OPENROUTER_API_KEY?Klucz API: "
export OPENROUTER_API_KEY
echo
```

Wklej klucz i naciśnij Enter. Klucz nie będzie widoczny podczas wpisywania ani zapisany w historii poleceń.

## 4. Wybierz zakres testu

### Jeden produkt z własnym zdjęciem

Podaj ścieżkę do swojego zdjęcia lub publiczny URL HTTP(S). Program wysyła jedno zapytanie bez ponowień.

```bash
swift run YarnColorCLI \
  --name "Drops Saga 04 grey whisper" \
  --description "Jasny szary melanż" \
  --image ~/Desktop/wloczka.jpg
```

Otrzymasz kolor, koszt w USD, czas odpowiedzi, zużycie tokenów i nazwę modelu. Opcjonalnie dodaj `--model ID`, aby wybrać inny model. Pomoc `swift run YarnColorCLI --help` działa offline.

### Pełna seria porównawcza

```bash
RUN_OPENROUTER_TESTS=1 swift test --filter liveOpenRouterEvaluation
```

Domyślnie test wykona maksymalnie **11 płatnych zapytań** do modelu `qwen/qwen3-vl-30b-a3b-instruct`, bez automatycznych ponowień.

Sprawdzi następujące przypadki.

| Produkt | Oczekiwany kolor |
|---|---|
| Drops Saga 04 grey whisper | szary |
| Denim | niebieski |
| Karnawał | wielokolorowy |
| Turkus | niebieski |
| Ecru | beżowy |
| Olive | zielony |
| Bordeaux | czerwony |
| Jesień | żółty |
| Metallic 21 | złoty |
| Metallic 22 | srebrny |
| Poranna mgła | różowy |

### Wznowienie po błędzie 429

Jeśli test zatrzymał się na `wine.png` z błędem `.rateLimited`, odczekaj, aż limit zapytań się odnowi. Następnie uruchom pozostałe pięć przypadków z przerwą między produktami.

```bash
RUN_OPENROUTER_TESTS=1 OPENROUTER_START_AT=wine.png OPENROUTER_DELAY_SECONDS=10 \
  swift test --filter liveOpenRouterEvaluation
```

Pierwsze zapytanie wychodzi od razu. Przerwa 10 s to przykład, faktyczny limit może być inny. Raport obejmuje tylko bieżące uruchomienie. Test nie zapisuje poprzednich odpowiedzi.

| Zmienna | Znaczenie |
|---|---|
| `OPENROUTER_START_AT` | Nazwa pliku z cases.json, od którego włącznie zacząć. Nieznana nazwa zatrzymuje test przed wysłaniem zapytań. |
| `OPENROUTER_DELAY_SECONDS` | Przerwa po odpowiedzi przed kolejnym produktem, od 0 do 3600 pełnych sekund. Domyślnie 0. |
| `OPENROUTER_MAX_RETRIES` | Od 0 do 3 dodatkowych prób na produkt. Domyślnie 0. Ponowienia mogą zwiększyć koszt. |

Jeżeli ustawisz `OPENROUTER_MAX_RETRIES=1`, test dla pięciu produktów wykona do 10 prób HTTP. Ponowienia obejmują HTTP 429, 500, 502, 503 i wybrane błędy ustanowienia połączenia. Biblioteka uwzględnia nagłówek `Retry-After`. Po wyczerpaniu prób test zatrzymuje serię i wskazuje plik do wznowienia.

## 5. Sprawdź wyniki

W terminalu otrzymasz raport zawierający:

- kolor rozpoznany i oczekiwany,
- identyfikator modelu,
- wersję promptu,
- procentową skuteczność,
- średni czas klasyfikacji,
- zużycie tokenów,
- sumę i średnią kosztów dla odpowiedzi ze znaną ceną oraz ich liczbę. Brak ceny nie oznacza zera.

## 6. Przetestuj prawdziwe zdjęcia włóczek

**Obecnie zestaw testowy zawiera syntetyczne próbki kolorów.**

Możesz otworzyć katalog ze zdjęciami poleceniem:

```bash
open Tests/AIProductClassificationTests/Fixtures
```

Podmień np. `saga.png` na prawdziwe zdjęcie Drops Saga 04 w formacie PNG i ponownie uruchom test.

Nazwy, opisy i oczekiwane kategorie znajdują się w [cases.json](Tests/AIProductClassificationTests/Fixtures/cases.json).

Po zakończeniu testów usuń klucz z bieżącej sesji terminala poleceniem `unset OPENROUTER_API_KEY`.
