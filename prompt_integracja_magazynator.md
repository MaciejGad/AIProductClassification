# Integracja AIProductClassification z Magazynatorem

Pracuj w repozytorium Magazynatora `/Users/bazyl/Code/Magazynier/magaziner_backend`. Zaimplementuj rozpoznawanie koloru włóczki w kroku 2 kreatora dodawania ofert Allegro (`/add-offers`). Skorzystaj z istniejącego pakietu Swift `../AIProductClassification`. Przed zmianami przeczytaj instrukcje obu repozytoriów, sprawdź stan Git i zweryfikuj opisane niżej miejsca w aktualnym kodzie. Przedstaw krótki plan i kontynuuj implementację. Zachowaj lokalne zmiany użytkownika.

## Efekt dla użytkownika

1. Po wybraniu produktów i kategorii użytkownik ustawia słownikowy parametr „Kolor” jako unikalny dla każdego produktu. W tym trybie pokaż przy polu przycisk „Rozpoznaj kolor AI”, a nad listą „Uzupełnij brakujące kolory AI (N)”. W trybie wspólnym wskaż, jak przełączyć parametr. Nie zmieniaj trybu samoczynnie, bo istniejąca funkcja przełączania usuwa wartości.
2. Przed uruchomieniem poinformuj, że nazwa, indywidualny opis oraz zdjęcie lub jego URL trafią do OpenRouter i mogą naliczyć opłatę. Dla serii pokaż liczbę kwalifikujących się produktów i poproś o potwierdzenie. Nie uruchamiaj AI przy wejściu w krok, generowaniu opisów, odtwarzaniu szkicu ani wystawianiu ofert.
3. Uzupełniaj wyłącznie puste pola. Oznacz sugestię jako pochodzącą z AI i pozwól ją zmienić zwykłym formularzem. Zachowaj wartości ręczne i odtworzone ze szkicu. Wyświetl stan pracy, wynik lub czytelny błąd przy właściwym produkcie. Nie blokuj ręcznej edycji przy niedostępności AI.
4. Zachowaj kolory w istniejącym szkicu i przekaż je do zwykłego procesu tworzenia ofert dopiero po decyzji użytkownika. Samo rozpoznanie nie może publikować ofert, wysyłać zdjęć do Allegro ani zmieniać danych w Shoperze.

## Pakiet i konfiguracja

- Magazynator to aplikacja Swift 6, Vapor, Fluent, Leaf i JavaScript. W `Package.swift` dodaj do targetu `App` produkt biblioteczny `AIProductClassification`. Nie dołączaj `YarnColorCLI`. Nie kopiuj promptu, schematu, listy kolorów, klienta HTTP ani logiki normalizacji. Zmiany wprowadzaj po stronie Magazynatora.
- Lokalnie dostępna jest zależność `.package(path: "../AIProductClassification")`. Sprawdź również `Dockerfile`, `Dockerfile.alpine-static`, Compose i workflow CI. Katalog sąsiedni nie jest domyślnie dostępny w czystym checkout ani w kontekście Docker. Użyj rzeczywistego źródła i wersji pakietu, jeśli są dostępne. W przeciwnym razie opisz i przygotuj budowanie z dwóch lokalnych repozytoriów oraz wskaż, czego brakuje do samodzielnego CI. Nie wymyślaj adresu Git ani tagu. Nie publikuj repozytoriów.
- Utwórz niewielki serwis wstrzykiwany do kontrolera. Współdziel instancję dostawcy między żądaniami, aby zachować wspólny limit współbieżności. Klucz `OPENROUTER_API_KEY` odczytuj wyłącznie na serwerze. Opcjonalne `OPENROUTER_MODEL` nadpisuje domyślny model biblioteki. Brak klucza ma wyłączać funkcję AI bez zakłócania startu aplikacji i reszty kreatora.
- Proponowane ustawienia początkowe to `maxConcurrentRequests: 1` i `maxRetries: 0`. Koszt ponowień ma być świadomą decyzją. Nie przekazuj klucza do Leaf, JavaScriptu, logów, szkicu, komunikatów błędów ani repozytorium. Nie loguj opisów, treści zapytań ani podpisanych URL.

## Backend i źródła danych

- Przejrzyj `Sources/App/Controllers/AddOffersController.swift`, modele w `Sources/App/Controllers/AddOffers/`, `ShopOfferDB` i `ShopProductImage`. Dodaj chroniony endpoint `POST /add-offers/classify-yarn-color` w istniejącej grupie z `AuthenticationMiddleware`. Użyj `req.requireAuthenticatedUser()` i istniejących zabezpieczeń żądań zmieniających stan.
- Przyjmij jeden produkt na żądanie. Odbierz `productId`, bieżące `name` i `uniqueDescription` z formularza. Sprawdź typy, rozmiary i dostęp użytkownika do produktu. Ogranicz zapytania do produktów i zdjęć przez `allegroUserId` zalogowanego użytkownika. Nie ufaj identyfikatorowi konta ani adresowi obrazu z przeglądarki. Dla cudzego lub nieistniejącego produktu nie wywołuj AI.
- Wybierz zdjęcie jak w `getAvailableProducts`, preferując `isMain`, następnie najniższe `position`. Przekaż publiczny URL HTTP(S) z zaufanego źródła sklepu. Nie używaj bezpośrednio `resolveImageURL`, bo ta metoda pobiera obraz i przesyła go do Allegro. Gdy brakuje właściwego zdjęcia, pomiń produkt i podaj przyczynę.
- Użyj aktualnej nazwy i indywidualnego opisu po ręcznych poprawkach. Nie podstawiaj `commonDescription`. Zaczekaj na zakończenie trwającego `generateDescriptionsFromSelectedProducts`. Jeśli indywidualny opis pozostanie pusty, pozwól na klasyfikację z nazwą, zdjęciem i pustym opisem. Normalizację HTML wykonuje biblioteka.

```swift
let result = try await classifier.classify(
    .init(name: name, description: uniqueDescription, image: .url(imageURL))
)
```

- Zwróć DTO z `productId`, `result.color.rawValue`, dostawcą, modelem, wersją promptu, opcjonalnym kosztem USD, licznikami tokenów i czasem w milisekundach. Zachowaj różnicę między zerem a brakiem danych. Mapuj `ClassificationError` na bezpieczne kody i komunikaty, w tym HTTP 429 dla `.rateLimited`. Błąd techniczny nigdy nie oznacza koloru „inny”.

## Formularz, słownik Allegro i szkice

- Pracuj w `Resources/Views/add-offers.leaf`, `Public/js/add-offers.js` i `Public/css/add-offers.css`. Użyj istniejącego `basePath` i zachowaj układ mobilny.
- Odczytaj parametr i słownik z aktualnej kategorii. `getCategoryParameters` filtruje obecnie po `required || requiredForProduct`. Nie traktuj opcjonalnego parametru jako obowiązkowego. W pierwszej wersji udostępniaj AI tylko wtedy, gdy kreator faktycznie wyświetla jednoznaczny parametr słownikowy „Kolor”. Nie zgaduj na podstawie innych pól zawierających słowo „kolor”.
- Dopasuj polską nazwę wyniku do dokładnie jednej pozycji `dictionary[].value` po normalizacji Unicode, białych znaków i wielkości liter. Zachowaj polskie znaki. Wpisz ID tej pozycji do `valuesIds`, a nie etykietę. Nie koduj ID na stałe. Brak dopasowania lub duplikat pozostawia pole bez zmian i wymaga decyzji użytkownika.
- Sprawdź `renderParameterInput` i `readParameterValueFromForm`. Pojedynczy select bez pustej opcji wybiera pierwszy kolor automatycznie. Zapewnij rzeczywisty stan pusty dla koloru i wyklucz puste ID z walidacji, szkicu i payloadu. Nie zmieniaj zachowania pozostałych parametrów.
- Korzystaj z `categoryParameterModes`, `productCategoryParameterValues[productId][paramId]`, `handleUniqueCategoryParameterChange` i `scheduleDraftSave()`. Zweryfikuj odtworzenie w `loadDraft` oraz `productCategoryParameters` w żądaniu tworzenia ofert. Nie dodawaj osobnej bazy wyników ani trwałego cache.

## Partie i kontrola kosztów

Użyj tej samej akcji dla jednego produktu i serii. Przetwarzaj produkty kolejno, z konfigurowalną przerwą między wywołaniami. Zablokuj podwójne wysłanie i zapewnij serwerowe ograniczenie częstotliwości dla użytkownika. Sam limit współbieżności nie reguluje liczby wywołań na minutę.

Pokazuj postęp, liczbę sukcesów, pominięć i błędów oraz sumę znanych kosztów z informacją o ich kompletności. Pozwól zatrzymać kolejkę i wznowić ją dla nadal pustych pól. Zachowaj sukcesy po błędzie produktu. Po 429, błędzie klucza lub braku środków wstrzymaj kolejne wywołania. Nie obiecuj zwrotu kosztu za przerwane zapytanie.

Powiąż odpowiedź z `productId` i sprawdź, czy od wysłania nie zmieniły się kategoria, parametr, tryb, dane wejściowe lub wartość pola. Odrzuć spóźnioną odpowiedź po edycji, usunięciu produktu, anulowaniu lub opuszczeniu kroku.

## Testy i zakończenie

Rozszerz testy w stylu `Tests/AppTests/AddOffersControllerTests.swift` oraz testy JS w Jest. Wstrzyknij atrapę klasyfikatora i kontrolowane oczekiwanie. Sprawdź co najmniej:

- brak sesji, cudzy produkt, brak klucza lub zdjęcia i brak płatnego wywołania w tych sytuacjach,
- aktualną nazwę i opis, wybór zdjęcia głównego oraz wynik „szary” dla Drops Saga 04 z atrapą,
- dopasowanie do właściwego ID, pustą opcję, niejednoznaczny słownik, zachowanie ręcznych zmian oraz zapis i odczyt szkicu,
- częściowe powodzenie serii, 429, zatrzymanie, wznowienie bez powtarzania sukcesów, spóźnioną odpowiedź i niepełne dane o kosztach,
- zgodność końcowego payloadu Allegro bez faktycznego wystawienia oferty.

Uruchom dostępne kompilacje i testy offline. Nie uruchamiaj płatnych zapytań, nie publikuj ofert i nie wdrażaj zmian. Uzupełnij dokumentację konfiguracji i ręcznej weryfikacji. Podsumuj zmienione pliki, wyniki testów, niezweryfikowane środowiska oraz pozostałe ograniczenia. Kryterium odbioru to możliwość uzupełnienia i poprawienia koloru konkretnego produktu, odtworzenia go ze szkicu i przekazania prawidłowego ID do istniejącego procesu tworzenia ofert bez naruszenia danych innych produktów.
