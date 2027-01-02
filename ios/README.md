# Lumora per iPhone e iPad

App leggera (iOS 15 o successivo): al primo avvio scarica il gioco da questo repository e poi si aggiorna da sola, come l'app Android. Le versioni nuove del gioco non chiedono di rifare l'app.

- `Sources/Updater.swift` download, verifica e aggiornamenti; `Pagina.swift` file e interfaccia `LumoraApp` per la pagina; `GameController.swift` schermo, pausa, salvataggio; `Copie.swift` copia di sicurezza dei mondi.
- `project.yml` descrive il progetto: `xcodegen` crea `Lumora.xcodeproj`. Senza un Mac lo compila GitHub (`.github/workflows/ios.yml`), che lascia `ios/prove/Lumora.ipa`, non firmato.
- Se qualcosa non va, sull'iPhone: app File > Sul mio iPhone > Lumora > `registro.txt`.
