# Notch-Pilot

Eigenständige, native macOS-App für Schnellaktionen rund um die Notch. Der erste
Entwicklungsstand nutzt die Menüleiste und enthält Timer, Stoppuhr mit Rundenzeit
und eine System-/Hell-/Dunkel-Auswahl. Der Timer zeigt zunächst nur die Restzeit.
Noch nicht enthalten: die Notch-Einblendung selbst, Timer-Benachrichtigungen,
Batterieanzeige, direkter Apple-Music-Start und eine DMG.

## Entwicklung

macOS 14 oder neuer und eine vollständige Xcode-Installation für die XCTest-Suite:

```sh
swift test
swift run NotchPilot
```

Falls das System nur auf die Command Line Tools verweist, lässt sich Xcode für den
einzelnen Testbefehl auswählen, ohne die globale Einstellung zu ändern:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

Der Build und zwei Zeitkern-Tests wurden unter macOS mit Xcode 27.2 geprüft.
Ein durchgeklickter Oberflächentest steht noch aus; dieser Stand ist keine DMG.

Der Zeitkern verwendet monotone Zeitpunkte statt eines laufenden Sekundenzählers.
Das Projekt enthält keine Fremdabhängigkeiten und übernimmt keinen Projektcode
aus anderen Notch-Apps. Es verwendet keine Netzwerkdienste oder Zugangsdaten.
