# Notch-Pilot

Eigenständige, native macOS-App für Schnellaktionen rund um die Notch. Der erste
Entwicklungsstand nutzt die Menüleiste und enthält Timer, Stoppuhr mit Rundenzeit
und eine System-/Hell-/Dunkel-Auswahl. Der Timer zeigt zunächst nur die Restzeit.
Noch nicht enthalten: die Notch-Einblendung selbst, Timer-Benachrichtigungen,
Batterieanzeige, direkter Apple-Music-Start und eine DMG.

## Entwicklung

macOS 14 oder neuer und Xcode Command Line Tools:

```sh
swift test
swift run NotchPilot
```

Der Zeitkern verwendet monotone Zeitpunkte statt eines laufenden Sekundenzählers.
Das Projekt enthält keine Fremdabhängigkeiten und übernimmt keinen Projektcode
aus anderen Notch-Apps. Es verwendet keine Netzwerkdienste oder Zugangsdaten.
