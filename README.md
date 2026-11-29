# Notch-Pilot

Eigenständige native macOS-Menüleisten-App mit Timer, Stoppuhr und Rundenzeiten,
Akkuanzeige sowie System-, Hell- und Dunkelmodus. Die Akkuanzeige liest den
Stand beim Öffnen und auf Wunsch erneut; sie fragt ihn nicht laufend ab.

Der Timer zeigt den Ablauf an und kann einmal den macOS-Systemton abspielen,
solange Notch-Pilot läuft. Im Leerlauf laufen keine sekündlichen Timer- oder
Stoppuhr-Anzeigeupdates. Eine Notch-Einblendung, Apple-Music-Steuerung und eine
DMG sind noch nicht Teil dieses Stands.

## Build und Tests

macOS 14 oder neuer. Für das App-Paket `NotchPilot.xcodeproj` in Xcode öffnen
und das Scheme **Notch-Pilot** bauen. Für die unabhängig laufenden Kern-Tests:

```sh
swift test
```

Wenn die Shell nur die Command Line Tools verwendet, lässt sich die vollständige
Xcode-Installation für den einzelnen Testbefehl auswählen:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

Der Xcode-App-Build für Apple Silicon und zehn Kern-Tests wurden mit Xcode 27.2
geprüft. Das App-Paket enthält die Metadaten für alle sechs Zeit-Aktionen.
Der Ablauf, Abbruch und Neustart wurden zusätzlich mit einem echten
Minutentimer auf macOS ohne geöffnetes Panel und mit ausgeschaltetem Ton geprüft.
Eine Hörprobe, ein Durchlauf in Kurzbefehle, deutsche Siri-Sprachbefehle und
die Akkuanzeige am Gerät stehen noch aus.

[GitHub Actions](https://github.com/michkffm/Notch-Pilot/actions) baut und
prüft die veröffentlichte Version auf einem gehosteten macOS-Runner.

## Kurzbefehle und Siri

Die App stellt über App Intents diese Aktionen bereit: Timer starten oder
abbrechen, Restzeit abfragen, Stoppuhr starten oder stoppen und eine Runde
speichern. Menüleiste und Aktionen im App-Prozess verwenden denselben Zustand.
Beim vollständigen Beenden wird der Zustand in diesem Stand nicht gespeichert.

Auf macOS ist der vorgesehene Ablauf, mit der jeweiligen Notch-Pilot-Aktion
einen eigenen Kurzbefehl anzulegen. Dann lässt sich der gewählte Name mit Siri
aufrufen. Ein eigener Name wie **Notch-Pilot Fünf-Minuten-Timer** vermeidet
Verwechslungen mit Apples Uhr. Die Beispiele sind bis zum Gerätetest keine
Bestätigung, dass die Sprachbefehle schon zuverlässig ausgelöst werden.

- [Apple: App-Aktionen für macOS](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts)
- [Apple: Kurzbefehle mit Siri ausführen](https://support.apple.com/en-mide/guide/shortcuts-mac/apd07c25bb38/mac)

Das Projekt verwendet keine Fremdabhängigkeiten und übernimmt keinen Code
anderer Notch-Apps. Der App-Code nutzt keine eigenen Netzwerkdienste oder
Zugangsdaten.
