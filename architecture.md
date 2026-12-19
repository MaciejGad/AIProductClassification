# Architektura

Pakiet udostępnia bibliotekę AIProductClassification i osobny program YarnColorCLI. Zależności biegną od klasyfikatora do protokołu AIProvider i od implementacji OpenRouterProvider do protokołu HTTPClient. Aplikacja tworzy te obiekty i odpowiada za cykl życia sekretów oraz ewentualne przechowywanie wyników.

YarnColorCLI korzysta z publicznego API biblioteki. Program odczytuje klucz ze środowiska, rozpoznaje format pliku na podstawie sygnatury i przekazuje dane lub publiczny URL do klasyfikatora. Ustawia maxRetries na 0, aby użytkownik sam decydował o ponowieniu płatnego wywołania. Biblioteka zachowuje własne wartości domyślne.

## Przepływ danych

1. YarnColorClassifier mierzy czas zegarem monotonicznym. DescriptionNormalizer usuwa typowe znaczniki, komentarze i bloki script/style lokalnie, rozdziela akapity i jednokrotnie dekoduje encje numeryczne, HTML 4 i polskie litery. To uproszczona normalizacja opisów sklepowych. Uszkodzony HTML i pełny zestaw encji HTML 5 pozostają poza zakresem. Wynik nie służy do bezpiecznego renderowania HTML.
2. YarnColorPrompt wersjonuje instrukcje. Nazwa i opis są osobnymi wartościami JSON w wiadomości użytkownika. Jedynym źródłem kategorii jest YarnColor.allCases. Klasyfikator koduje własny schemat przez Encodable i przekazuje go w AIRequest jako Data, dzięki czemu kolejny klasyfikator może zmienić jego strukturę.
3. OpenRouterProvider sprawdza konfigurację, uzyskuje miejsce w kolejce i dopiero wtedy koduje obraz. JSONSerialization osadza dowolny obiekt schematu w treści Chat Completions bez podwójnego kodowania. Odpowiedź HTTP dekoduje Decodable. Dane dostawcy nie przenikają do schematu produktu.
4. URLSessionHTTPClient używa sesji efemerycznej i odrzuca przekierowania. Zwraca status, treść i Retry-After. Decyzję o ponowieniu POST podejmuje dostawca. RetryPolicy przyjmuje funkcję oczekiwania, co pozwala testować rozkład opóźnień bez czekania. Domyślne okna wynoszą 0,5–1 s, 1–2 s, 2–4 s, a dla dalszych prób rosną do 16–32 s. Wskazanie serwera jest dolną granicą.
5. Dostawca wymaga jednej zakończonej odpowiedzi stop. Zwraca nazwę usługi, identyfikator z odpowiedzi (w razie braku skonfigurowany model), opcjonalne liczniki i koszt Decimal. Nie przekazuje treści błędów serwera ani surowych błędów transportu. Klasyfikator sprawdza pojedyncze pole color i dokładną wartość enum. Czas wyniku obejmuje przygotowanie danych, oczekiwanie, ponowienia i walidację.

## Skład i długość

YarnDetailsClassifier korzysta z tego samego protokołu AIProvider, ale wysyła AIRequest bez obrazu. YarnDetailsPrompt ma własną wersję, schemat i listę kategorii z YarnComposition.allCases. Po normalizacji wycina końcowy fragment opisu (do 1000 znaków, od granicy słowa). Oba pola odpowiedzi są wymagane, a null oznacza brak informacji w opisie. Klasyfikator odrzuca brakujące, dodatkowe i powtórzone pola, kategorie spoza listy oraz długość mniejszą od 1.

## Równoległość i anulowanie

Partia tworzy najwyżej maxConcurrentRequests aktywnych zadań w grupie. Kolejne miejsce jest obsadzane po zakończeniu wcześniejszego zadania. Tylko zadanie nadrzędne zapisuje wynik pod pierwotnym indeksem. Anulowanie zatrzymuje dodawanie zadań. Każdy niewykonany element zachowuje CancellationError.

Aktor RequestLimiter współdzielony przez kopie dostawcy ogranicza również równoległe partie i pojedyncze wywołania. Anulowanie usuwa oczekujące zadanie z kolejki FIFO. Miejsce pozostaje zajęte podczas ponowień, aby ograniczyć liczbę przygotowanych obrazów w pamięci. Osobno skonstruowani dostawcy mają niezależne limity.

## Rozszerzenia

Nowy dostawca implementuje AIProvider i tłumaczy AIRequest na własne API. Nowy klasyfikator korzysta z istniejącego protokołu i definiuje dane wejściowe, prompt, schemat i walidację. Nowy model OpenRouter wymaga jedynie zmiany konfiguracji i sprawdzenia dostępnych parametrów trasy. Dla własnego cache aplikacja powinna uwzględnić treść produktu, wersję obrazu, dostawcę, model, ustawienia generowania i promptVersion.
