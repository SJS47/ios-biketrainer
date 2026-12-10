# Trainer für iPhone

Eigene Rollentrainer-App mit virtuellen Gängen, Zwift Click, Pulszonen, Live-Aktivität
und Upload zu Garmin Connect über Home Assistant. Gebaut mit [xtool](https://github.com/xtool-org/xtool)
als SwiftPM-Projekt, installiert über AltStore Classic.

- **Anleitung:** [ANLEITUNG.md](ANLEITUNG.md)
- **Fertige IPA:** Actions → letzter erfolgreicher Lauf → Artefakt `Trainer-IPA`
- **Kern-Tests:** `cd DevTests && swift test` (läuft auch unter Linux)

| Ordner | Inhalt |
|---|---|
| `Sources/TrainerCore` | FIT-Datei, Physik, Trainer- und Click-Protokoll, Zonen, Bestwerte (ohne iOS) |
| `Sources/TrainerShared` | Farben und Daten der Live-Aktivität |
| `Sources/Trainer` | Die App (SwiftUI, CoreBluetooth, Audio, Live-Aktivität) |
| `Sources/TrainerWidget` | Live-Aktivität für Sperrbildschirm und Dynamic Island |
| `.github/workflows` | Build auf einem Mac bei GitHub, Simulator-Bildschirmfotos |
