# Plan pierwszej wersji

1. Zweryfikować API i środowisko. Sprawdzono katalog endpointów Qwen (DeepInfra deklaruje structured_outputs, response_format i wejście obrazowe), dokumentację multimodalności, schematów i usage. Dostępne Swift 6.4, Xcode 27 i SDK static Linux.
2. Zachować osobne repozytorium. Utworzyć pakiet w trybie Swift 6 i publiczne typy danych oraz protokół dostawcy.
3. Dodać transport URLSession, kodowanie OpenRouter, klasyfikator, normalizację HTML i lokalną walidację.
4. Zmapować błędy, dodać bezpieczne ponowienia, limit dostawcy i uporządkowane wyniki partii.
5. Pokryć kontrakt testami offline. Oddzielić płatną ocenę modeli od CI.
6. Przygotować CI i dokumentację. Sprawdzić build, testy, kompilacje docelowe i kryteria akceptacji. Oddzielnie odnotować zakres weryfikacji bez wywołań produkcyjnych.

## Weryfikacja pierwszej wersji

- Zakończono etapy 1–6. Swift 6.4, kompilacja macOS ARM64 ze strict-concurrency=complete, testy Swift Testing offline (16 zaliczonych). Przykłady klasyfikacji z README przeszły swiftc -typecheck.
- Kompilacje docelowe zakończone powodzeniem dla iOS ARM64 (minimum 16.0) oraz aarch64-swift-linux-musl. Na tych platformach nie wykonywano testów lokalnie.
- GitHub Actions przygotowane do uruchomienia po publikacji. Płatnej oceny OpenRouter nie wykonywano. Zestaw porównawczy zawiera syntetyczne próbki.
