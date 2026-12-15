# Praca nad AIProductClassification

- Zachowaj samodzielny Swift Package, Swift 6 i ścisłą współbieżność. Używaj typów Sendable i strukturalnej współbieżności. Importuj FoundationNetworking warunkowo.
- Utrzymaj kierunek zależności opisany w architecture.md. Reguły klasyfikacji należą do Classifiers, mapowanie API do Providers, a transport do Networking. Unikaj zależności od aplikacji, platformowych typów obrazów i warstwy trwałości.
- Zmiana promptu, schematu lub znaczenia kategorii wymaga przeglądu wersji promptu, testów i zestawu oceny. Generuj kategorie z YarnColor.allCases. Nie zastępuj błędów technicznych domyślną kategorią.
- Nie zapisuj sekretów ani rzeczywistych nagłówków autoryzacji. Przed zmianą kontraktu OpenRouter sprawdź dokumentację oraz parametry dostępnych tras.
- Dodawaj testy Swift Testing z atrapą HTTP. Dla retry wstrzykuj oczekiwanie. Domyślnie wykonuj `swift build` i `swift test --skip liveOpenRouterEvaluation`. Test płatny wymaga wyraźnej zgody i świadomego włączenia. Nie włączaj go w CI.
- Przy zmianach platformowych sprawdź również kompilację iOS i Linux według .github/workflows/ci.yml. Podawaj oddzielnie wyniki kompilacji, testów offline i ewentualnej oceny rzeczywistego modelu.
