# Notch-Pilot

**Deutsch** · [English](README.en.md)

Eigenständige native macOS-Menüleisten-App mit Timer, Stoppuhr und Rundenzeiten,
Akkuanzeige sowie System-, Hell- und Dunkelmodus. Die Anzeige unterscheidet
Akkubetrieb, angeschlossen ohne Laden, laufendes Laden und voll am Netz.
Bei geöffnetem Menü reagiert sie auf Systemmeldungen, ohne den Akkustand
in einem festen Intervall abzufragen.

Der Timer bietet 1-, 5-, 15- und 25-Minuten-Direktstarts, eigene Minuten und
Sekunden, Pause/Fortsetzen und orangefarbene Striche für die bereits
verstrichene Zeit. Die Stoppuhr kombiniert große Ziffern mit einer
Sekundenmarke, einer farbigen Rundenliste und einem Vergleichsbalken. Ab macOS 15 zeigt das native Menüleistensymbol **NP** die laufende Restzeit
an. Ein Klick öffnet das vollständige Dashboard. Unter macOS 14 bleibt der
bisherige SwiftUI-Menüleistenzugang erhalten.

Der Timer zeigt den Ablauf an und kann einmal den macOS-Systemton abspielen,
solange Notch-Pilot läuft. Im Leerlauf laufen keine sekündlichen Timer- oder
Stoppuhr-Anzeigeupdates. Die App startet in der Menüleiste. Auf einem
Hauptbildschirm mit erkannter Notch zeigt **Zahnrad → Notch-Vorschau anzeigen**
eine kompakte Vorschau direkt darunter. Sie fängt keine Mausklicks ab und
schließt sich nach sechs Sekunden oder bei einem Bildschirm- oder
Schreibtischwechsel. Es gibt noch keine Aktivierung per Mauszeiger.

Für einen laufenden oder pausierten Timer steht außerdem **Timer an der Notch
anzeigen** im Finder-Timerfenster oder im Zahnradmenü des Dashboards zur
Verfügung. Diese optionale Live-Anzeige bleibt beim Schließen des Timerfensters
sichtbar. Über **Notch-Anzeige ausblenden** lässt sie sich schließen; die
App schließt sie außerdem beim Abbruch oder Ablauf des Timers sowie bei einem
Bildschirm- oder Schreibtischwechsel. Sie ist kein natives Menüleistensymbol
und erscheint nicht automatisch beim App-Start.

Im **Timer**-Tab startet **Fokus 25/5 starten** vier Fokusphasen von je
25 Minuten mit drei Pausen von je 5 Minuten. Nach der vierten Fokusphase
endet die Runde ohne weitere Pause. Ein laufender oder pausierter Timer
muss zuerst beendet werden. Pause, Fortsetzen und Abbrechen steuern die
aktuelle Sitzung über dieselben Bedienelemente.

## Timer, Dateiablage und Dashboard über den Finder öffnen

Wenn das Menüleistensymbol nicht sichtbar ist, öffnen Sie die App im Finder.
Der normale erste Start öffnet weder das Timer- noch das Ablagefenster.
Läuft Notch-Pilot bereits und sind keine seiner Fenster sichtbar, öffnen Sie
dieselbe App im Finder erneut. Das kleine Timer-Fenster erscheint; über
**Dateiablage** öffnen Sie darin ein separates Ablagefenster. Ab macOS 15
öffnet **Dashboard als Fenster öffnen** oder der Eintrag **Fenster → Notch-Pilot**
das vollständige Dashboard.
Das Schließen des Timer-Fensters setzt einen laufenden oder pausierten Timer
nicht zurück. Der Timer endet vorzeitig nur über **Abbrechen** oder wenn Sie
die App beenden.

Der Finder-Zugang bleibt eine Alternative. Im macOS-Praxistest vom
24. Dezember 2026 waren **NP**, die laufende Restzeit und das per Klick
geöffnete Dashboard mit [`456d8e2`](https://github.com/michkffm/Notch-Pilot/commit/456d8e2bc378ac407e71bd31feb3b6c6e1960ea6) sichtbar. Pause, Fortsetzen und Abbrechen wurden im Dashboard geprüft.
Für macOS 14 steht ein eigener Praxistest noch aus.
Eine Testdatei konnte aus dem Finder in die Ablage gezogen und unverändert
zurückkopiert werden (`915f7a3`). Spotify-Start, Pause, Fortsetzen und die
zugehörige Statusanzeige wurden mit `f3d4021` praktisch bestätigt. Mit dem
Quellstand `b34bef4` lief der Live-Countdown sichtbar unter der Notch weiter,
auch nachdem das Timerfenster geschlossen wurde. Pause, Fortsetzen,
Ausblenden und Abbrechen wurden bedient; das anschließende Verschwinden der
Anzeige wurde zunächst nicht gesondert visuell bestätigt. Am 23. Dezember
wurden Ablauf, Ausblenden und Abbrechen mit der Korrektur `bf7c1b4` geprüft.

Mit `456d8e2` bestanden lokal und im [GitHub-Prüflauf 51590085566](https://github.com/michkffm/Notch-Pilot/actions/runs/51590085566)
128 automatisierte Tests und der Release-Build. Die Test-DMG wurde in beiden
Umgebungen eingebunden, geprüft und ausgeworfen. Das ist keine Notarisierung
und keine Bestätigung des Erststarts aus einer Browser-heruntergeladenen DMG.

Zusätzliche Mac-Praxisprüfungen vom 24. Dezember: eigene Timer-Dauern, Stoppuhr/CSV, vollständiger kurzer HIIT-Ablauf, Tabata-Bedienung, Hell/Dunkel/System, vier Sprachen und Bildschirmfoto-Aufruf. Kalenderansicht und Zwischenablage-Export wurden mit synthetischen Testdaten geprüft. Die Korrekturen für lesbare Datenschutzhinweise (`f00e072`) sowie einheitliche Timer-Dauer und Rückmeldung im Verlauf (`1b29a0c`) wurden praktisch bestätigt. Für `1b29a0c` bestanden lokal alle 128 Tests, Release-Build und DMG-Prüfung. Bei einer 30-Sekunden-Messung im Leerlauf war kein CPU-Zeit-Zuwachs messbar; der residente Speicher lag bei rund 101 MiB. Keine Bestätigung echter Kalender- oder Zwischenablageberechtigungen oder einer Langzeitmessung.

Zusätzliche Mac-Praxisprüfungen vom 25. Dezember: Gesprochene Timer-, Runden- und HIIT-Ansagen wurden gehört. Stoppuhr- und Timer-Striche blinkten sichtbar; der neue Farbwähler im Dashboard mit Farbvorlagen und RGB-Reglern sowie individueller Rundenfarbe und Rücksetzen wurde praktisch geprüft (`2266db9`). Die Rundenansage verwendet jetzt dieselbe Zehntelsekunden-Präzision wie die Anzeige; die Korrektur (`7451c19`) wurde automatisiert in vier Sprachen geprüft, aber nicht erneut separat gehört. Alle 129 Tests, Release-Build und DMG-Prüfung bestanden lokal und im [GitHub-Prüflauf 51809278976](https://github.com/michkffm/Notch-Pilot/actions/runs/51809278976).

Zusätzliche Mac-Praxisprüfungen vom 27. Dezember: Das native Menüleistensymbol zeigte beim Pausieren die Restzeit und nach Ablauf ein Abschlusszeichen (`828823f`). Der Zwischenablage-Verlauf verwirft nach einer zurückgestellten Systemuhr Einträge mit zukünftigem Zeitstempel; der Schutz beim Laden, Kopieren und Exportieren wurde mit Testdaten geprüft. Die Schnellübersetzung Deutsch–Englisch und Englisch–Deutsch funktionierte im nativen Fenster; nach dem Schließen und erneuten Öffnen bleiben die Sprachen erhalten, Eingabe und Ergebnis werden verworfen (`37f1fdf`). Für diesen Stand bestanden lokal 130 Tests und der Release-Build; im [GitHub-Prüflauf 52138140832](https://github.com/michkffm/Notch-Pilot/actions/runs/52138140832) bestanden ebenfalls 130 Tests, Build und DMG-Prüfung. Das ist der neuere Quellstand, nicht die herunterladbare Alpha 4.

Am 27. Dezember wurde die Wiederherstellung der Systemlautstärke nach einer manuellen Änderung korrigiert (`0e14bb1`). Der ursprüngliche Rohwert wurde auf dem Mac exakt wiederhergestellt; eine zwischenzeitliche Änderung oder ein Wechsel des Ausgabegeräts verhindert die Rückstellung. Alle 132 lokalen Tests und der Release-Build bestanden. Am 28. Dezember wurde für [denselben Quellstand](https://github.com/michkffm/Notch-Pilot/commit/0e14bb158898060936ee888c010148b6e94407a5) eine DMG erstellt, ihre Prüfsumme, die Ad-hoc-Signatur der App und der Inhalt des nur lesend eingebundenen Abbilds geprüft und das Abbild ausgeworfen. Die beiden GitHub-Runner-Versuche für diesen Commit wurden vor dem Test abgebrochen; dies ist keine fehlgeschlagene Codeprüfung. Die veröffentlichte Alpha 4 bleibt unverändert und ist nicht von Apple notarisiert.

## Screenshots

Die echte macOS-App mit einem pausierten Fünf-Minuten-Timer und Beispieldaten. Die Akkuanzeige zeigt einen simulierten Ladestand.

| Dunkel | Hell |
| --- | --- |
| ![Notch-Pilot: pausierter Timer im Dunkelmodus](docs/screenshots/notch-pilot-timer-dark.png) | ![Notch-Pilot: pausierter Timer im Hellmodus](docs/screenshots/notch-pilot-timer-light.png) |

## Testversion herunterladen

[Notch-Pilot 0.1.0 Alpha 4](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.4)
basiert auf dem geprüften Quellstand `7451c19` und enthält die Test-DMG für
Apple Silicon. [DMG herunterladen](https://github.com/michkffm/Notch-Pilot/releases/download/v0.1.0-alpha.4/Notch-Pilot-test.dmg).
Die DMG ist ad hoc signiert und **nicht von Apple notarisiert**. Gatekeeper
blockierte den normalen Erststart der heruntergeladenen Alpha 2. Der Erststart
nach Download wurde für Alpha 4 nicht separat bestätigt. Sicherheitseinstellungen
unverändert lassen. Für reguläre Nutzung auf einen notarisierten Build warten
oder den Quellcode lokal mit Xcode testen.

SHA-256: `df229ebf7c620c639efb843144cf3129babb7770ae1661714103cd09433d49ad`.
Die heruntergeladene Datei wurde bytegenau mit der geprüften DMG verglichen.
[Alpha 3](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.3),
[Alpha 2](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.2)
und [Alpha 1](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.1)
bleiben als ältere Testversionen verfügbar.

## Lokaler Build ohne Developer ID (Apple Silicon)

Wer die Entwicklung testen möchte, kann den Quellcode auf dem eigenen Mac
mit vollständigem Xcode bauen. Im Repository:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/build-local-app.sh "$HOME/Downloads"
```

Das Skript legt die App in einem neuen Unterordner ab. Es installiert oder
startet nichts, hinterlegt keine Zertifikate und lässt Gatekeeper unverändert.
Xcode baut die App ohne Developer ID. Das Skript versieht nur das lokal
gebaute Paket mit einer zertifikatslosen Ad-hoc-Signatur und prüft sie nach
dem Kopieren. Eine solche Signatur ist nicht zur Veröffentlichung gedacht.
Der Build ist für Tests aus lokalem Quellcode gedacht, **nicht** als bereits
installierbare DMG oder als Ersatz für eine notarisiert veröffentlichte App.
Reale Automation (Musik), Siri und Gatekeeper sind damit nicht automatisch
geprüft.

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

Der App-Build für Apple Silicon und die automatisierten Swift-Tests laufen
auf macOS. Die Sprachkataloge lassen sich auch ohne Mac mit
`python3 scripts/check-localizations.py` prüfen. Das App-Paket enthält die Metadaten für neun Aktionen
für Timer, Fokus und Stoppuhr in Deutsch, Englisch, Französisch und Spanisch.
Der Intervalltimer durchlief Vorbereitung, Belastung, Pause/Fortsetzen,
Erholung und Abschluss mit echter Uhr, ohne Ton. Die
verschlüsselte Ablage wurde mit Beispieldaten und einem Testschlüssel geprüft.

Die Vorschau diente zum Test von Timer, Stoppuhr, Rundenansicht und der
zentrierten Akkuanzeige. Spotify-Start, Pause und Fortsetzen wurden mit `f3d4021` praktisch geprüft.
Die gesprochene Siri-Restzeit wurde mit einem lokalen Entwicklungssignatur-Build
bestätigt. Die deutschen Timer-, Runden- und HIIT-Ansagen wurden praktisch gehört; die korrigierte Rundenpräzision wurde automatisiert geprüft. Offen bleiben unter anderem das Speichern in einem synchronisierten OneDrive-Ordner, die echte Zwischenablage- und Kalenderfreigabe sowie der Praxistest unter macOS 14. Es handelt sich um einen Entwicklungsstand, nicht um eine notarisiert veröffentlichte Distribution.

[GitHub Actions](https://github.com/michkffm/Notch-Pilot/actions) prüft den
Stand auf `main`: automatisierte Tests, macOS-Build und Integrität der lokal
erzeugten DMG. Bei verfügbarer Grafiksitzung öffnet der Test zudem das
Dashboard mit `--dashboard` und schließt die Test-App wieder. Der Lauf lädt
keine DMG hoch und prüft nicht den Erststart aus dem Alpha-Download.

Der Dashboard-Start bestätigt weder die Bedienung über die Menüleiste noch
echte Apple-Music- oder Spotify-Wiedergabe, gesprochene Siri-Befehle oder
Schnellübersetzung. Für diese Prüfungen, Finder und den Erststart aus einer
heruntergeladenen DMG gibt es die [macOS-Testcheckliste](docs/macos-acceptance.md).

## Apple Music und Spotify

Der Player lässt sich zwischen Apple Music und der Spotify-Desktop-App
umschalten. Er hat drei Tasten: vorheriger Titel, Wiedergabe/Pause und nächster
Titel. Die mittlere Taste öffnet Musik bei Bedarf und versucht den aktuellen
Titel abzuspielen. Notch-Pilot wählt keine andere Musik aus, wenn nach dem
Beenden kein Titel mehr geladen ist. Die Statusanzeige bezieht sich auf den
letzten Befehl; der Player wird nicht regelmäßig abgefragt.

Beim ersten Befehl kann macOS für den gewählten Player um Erlaubnis bitten.
Bei einer Ablehnung lässt sich das unter **Systemeinstellungen → Datenschutz &
Sicherheit → Automation** ändern. Zum Testen dieser Berechtigung braucht es
das aus Xcode gebaute und signierte App-Paket, nicht `swift run`.

Der Einsatz auf einem Mac mit freigegebener Automation und vorhandener
Warteschlange muss separat vom Build geprüft werden: Start bei geschlossener
App, Vor/Zurück, Umschalten von Wiedergabe und Pause, leere Wiedergabeliste
und verständliche Rückmeldung bei verweigerter Automation.

Der Lautsprecher im Player-Bereich liest erst beim Öffnen den Pegel des
gewählten, laufenden Players. Regleränderungen werden erst mit **Anwenden**
übernommen. Die Systemlautstärke und andere Programme bleiben unangetastet.
Die Lautstärke bei Spotify Connect oder externen Ausgabemodi ist nicht geprüft.

## Schnellübersetzung

Ab macOS 15 öffnet **Einstellungen → Schnellübersetzung** ein separates
Fenster. Text selbst eingeben oder mit ⌘V einfügen, Ausgangs- und Zielsprache
auswählen und dann **Übersetzen** drücken. Deutsch, Englisch, Französisch und
Spanisch stehen als Auswahl bereit; macOS prüft die gewählte Kombination.
Notch-Pilot merkt sich nur die beiden gewählten Sprachen. Wählen Sie auf
einer Seite die Sprache der anderen, tauschen die Sprachen ihre Plätze.
Apple Translation verarbeitet den Text auf dem Gerät. Fehlende Sprachmodelle
kann macOS nach Rückfrage herunterladen; Notch-Pilot nutzt keinen eigenen
Übersetzungsdienst und fragt die Zwischenablage nicht von sich aus ab. Das
Fenster speichert keinen Text und verwirft ihn beim Schließen. Kopieren ist
optional; die App schließt diesen Kopiervorgang aus ihrem Verlauf aus.
Auf macOS 14 ist die Übersetzung nicht verfügbar.

## Zwischenablage und Sprachen

Die Aufzeichnung von Texten und Links startet erst beim ausdrücklichen
Einschalten in der laufenden Sitzung. Sie hält bis zu 1.000 Einträge für 24 Stunden im verschlüsselten
lokalen Verlauf; markierte vertrauliche, vorübergehende und von anderen
Geräten kopierte Inhalte werden übersprungen. Nicht markierte Geheimnisse
können technisch nicht zuverlässig erkannt werden. Pausieren stoppt neue
Aufnahmen. Bei aktiver Suche können Sie alle Treffer markieren oder abwählen.
Ausgeblendete Markierungen bleiben erhalten und werden separat angezeigt.
Markierte Einträge lassen sich gezielt löschen oder als Textdatei
speichern. OneDrive ist ein optionaler Ordner im Speicherdialog, keine
automatische Synchronisierung des Verlaufs. Bilder und Dateien werden in
diesem Stand nicht als Verlaufseintrag gespeichert.

Die Oberfläche startet auf Deutsch; unter **Einstellungen → Sprache**
stehen auch Englisch, Französisch und Spanisch zur Wahl. Systemdialoge
verwenden die macOS-Sprache. Siri-Sätze sind nicht Teil des Sprachwechsels.

## Bildschirmfoto

**Zahnrad → Bildschirmfoto** öffnet die integrierte macOS-Werkzeugleiste.
Notch-Pilot selbst nimmt nichts auf. Ausschnitt, Aufnahme und Speicherort
wählen Sie in macOS. [Apple: Bildschirmfoto verwenden](https://support.apple.com/de-de/guide/mac-help/mh26782/mac)

## Kalender

**Zahnrad → Kalender** zeigt heutige laufende und kommende Termine sowie die
Termine für morgen. Pro Tag werden bis zu zwölf Termine gezeigt. Die Zahl
weiterer Termine steht unter der Liste, falls es mehr sind. Farben und
Kalendername helfen bei der Zuordnung. Erst
nach Ihrer Freigabe liest die App über Apples Kalender-Schnittstelle; macOS
bezeichnet die dafür nötige Freigabe als Vollzugriff. Die App bearbeitet keine
Termine, speichert keine Kalenderdaten und überträgt nichts. Sie fragt nicht im
Hintergrund ab. Die Berechtigung lässt sich in den Systemeinstellungen unter
**Datenschutz & Sicherheit → Kalender** widerrufen.

Die Mondphasen für heute und morgen erscheinen auch ohne Kalenderfreigabe.
Die Daten stammen aus einer lokal eingebauten Tabelle des
[U.S. Naval Observatory (Circular 169)](https://aa.usno.navy.mil/downloads/Circular_169_coverupdate.pdf).
Außerhalb des hinterlegten Zeitraums (Januar 2026 bis Mai 2028) zeigt die
App eine gekennzeichnete Schätzung. Es gibt dafür weder eine Netzabfrage noch
eine Standortfreigabe.

Das Kalenderwetter ist beim Öffnen aus. Nach Einschalten wird einmalig die
Vorhersage für **Frankfurt am Main (Flughafen)** abgerufen. Es gibt keine
automatischen Hintergrundabrufe und keinen GPS-Zugriff; der DWD erhält dabei
die IP-Adresse der Verbindung. Ist kein vollständiger Temperaturbereich
verfügbar, zeigt die App keinen geschätzten Bereich an.

Datenbasis: [Deutscher Wetterdienst (DWD), MOSMIX-L](https://www.dwd.de/DE/leistungen/met_verfahren_mosmix/met_verfahren_mosmix.html),
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Stundenwerte werden
zu Temperaturspannen zusammengefasst. Es handelt sich um Vorhersagen, nicht um
Messwerte oder Wetterwarnungen.

## Dateiablage

Im Zahnradmenü unter **Dateiablage** Dateien auswählen. Die Ablage hält bis zu
20 Verweise nur bis zum Beenden von Notch-Pilot. Das Ordnersymbol zeigt die
Originaldatei im Finder an, ohne sie zu öffnen. Beim Hinzufügen oder Entfernen
eines Verweises wird die Originaldatei weder kopiert noch verschoben noch
hochgeladen. Mit **Dateiablage anheften** bleibt der Zugriff neben dem
Zahnrad sichtbar. Ziehe eine Datei aus dem Finder auf die markierte Fläche,
um sie abzulegen. Zum Herausziehen ziehe am Dateinamen in der Liste.
Notch-Pilot bietet dem Ziel nur **Kopieren** an, nicht Verschieben. Das Ziel
entscheidet, ob es die Datei annimmt; der Verweis bleibt in der Ablage.
Ab macOS 15 bleibt das separate Ablagefenster beim Wechsel zum Finder geöffnet.

## Training, Signale und Farben

HIIT und Tabata stehen in eigenen Reitern. Die Vorlagen (HIIT: 30/15 Sekunden
und 10 Runden; Tabata: 20/10 Sekunden und 8 Runden) lassen sich ändern. Die
Anzeige zeigt die jeweilige Phase, Runde und den nächsten Abschnitt.
**Vorherige Phase** und **Nächste Phase** beginnen den gewählten Abschnitt
mit seiner vollen Dauer. Ein pausiertes Training bleibt dabei pausiert.
Vorbereitungszeiten von 3, 5 oder 10 Sekunden sind optional. Die Stoppuhr
exportiert Rundenzeit und Gesamtzeit als CSV über den Speicherdialog.

Unter **Töne & Ansagen** lassen sich Signalton, Ansageabstand, letzte Sekunden,
Rundendurchsagen und Trainingsphasen unabhängig einstellen. Sprache ist
standardmäßig aus. **Farben & Hinweise** verwaltet die einzelnen Anzeigefarben,
Rundenfarben und kurze optionale Hinweise. „Bewegung reduzieren“ unterdrückt
das Blinken.

## Kurzbefehle und Siri

Die App stellt über App Intents diese Aktionen bereit: Timer starten,
pausieren, fortsetzen oder abbrechen, Restzeit abfragen, Stoppuhr starten oder stoppen und eine Runde
speichern. Menüleiste und Aktionen im App-Prozess verwenden denselben Zustand.
Beim vollständigen Beenden wird der Zustand in diesem Stand nicht gespeichert.

macOS unterstützt keine automatisch bereitgestellten App-Kurzbefehle.
Erstelle in **Kurzbefehle** einen eigenen Kurzbefehl und suche in der
Aktionsbibliothek nach **Notch-Pilot**. Füge zum Beispiel **Notch-Pilot-Restzeit abfragen**
hinzu und nenne den Kurzbefehl **Pilot Restzeit**. Füge als letzte Aktion
**Stoppen und ausgeben** hinzu und wähle das Ergebnis der Restzeit-Aktion
als Ausgabe. Stelle **Wenn keine Ausgabe möglich ist** auf **Antworten**
und verwende dort dasselbe Ergebnis. So kann der Kurzbefehl den Restzeittext
ausgeben, statt den Abschluss nur mit „Fertig“ zu bestätigen.

Führe den Kurzbefehl zuerst in **Kurzbefehle** aus. Sage anschließend auf dem
Mac „Hey Siri, Pilot Restzeit“. Ohne laufenden Timer soll Siri melden,
dass kein Notch-Pilot-Timer läuft. Wenn macOS die Aktion nicht anzeigt oder
nicht ausführen kann, ist ein wiederholter Sprachbefehl kein Ersatz für
die Prüfung der App-Registrierung und Signatur.

Die lokal mit Apple Development signierte Testversion wurde mit Siri ohne
laufenden Timer und mit laufendem Timer geprüft. Der Test mit laufendem Timer
bestätigt die gesprochene Restzeit, nicht ihre sichtbare Anzeige unmittelbar in
der macOS-Menüleiste. Der Siri-Test gilt für den separat signierten Entwicklungsbuild, nicht für den heruntergeladenen Alpha-2-Build.

Für den Fokus-Timer füge stattdessen **Fokus 25/5 starten** hinzu. Ein laufender
oder pausierter Timer wird nicht ersetzt. Die Restzeit-Aktion meldet die Zeit
der aktuellen Phase, nicht die ganze Sitzung. Die Fokus-Aktion ist nicht in
der Alpha-1-DMG enthalten.

- [Apple: Einen Kurzbefehl erstellen](https://support.apple.com/en-ie/guide/shortcuts-mac/apd84c576f8c/mac)
- [Apple: App-Aktionen für macOS](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts)
- [Apple: Kurzbefehle mit Siri ausführen](https://support.apple.com/en-mide/guide/shortcuts-mac/apd07c25bb38/mac)
- [Apple: Ausgabe eines Kurzbefehls festlegen](https://support.apple.com/de-de/guide/shortcuts-mac/apda9578f70f/mac)

Das Projekt übernimmt keinen Code anderer Notch-Apps. Für das Entpacken
der DWD-Wetterarchive verwendet es ZIPFoundation als fest versioniertes
Swift-Paket. Der [MIT-Lizenztext](Sources/NotchPilot/Resources/ZIPFoundation-LICENSE.txt) liegt im Quellcode
und wird der App beigelegt. Die App betreibt keinen eigenen Netzwerkdienst
und benötigt keine Zugangsdaten.

## Bedienideen und Abgrenzung

Inspiriert von [Apple Uhr: Timer](https://support.apple.com/guide/clock-mac/set-timers-apdw3d5aebf9/mac),
[Apple Uhr: Stoppuhr](https://support.apple.com/guide/clock-mac/use-a-stopwatch-apdwf3f9543b/mac),
[Apple Music MiniPlayer](https://support.apple.com/guide/music/mus71d7dcfce/mac)
und [OneNotch](https://www.tryonenotch.com/features). Notch-Pilot verwendet
ein eigenes Layout und kopiert keine Implementierung oder Medien. Schnellstart
und Restzeit sollen ohne zusätzliche Menüs erreichbar sein. Aktivitäten sollen
keine kontinuierlichen Updates verursachen, wenn sie nicht gebraucht werden.

### Test-DMG mit GitHub Actions

Die regulären Checks für `main` prüfen eine lokal erzeugte DMG, laden aber
keinen Download hoch. Der separate Workflow **macOS test DMG** lädt bei
erfolgreicher Prüfung ein auf sieben Tage befristetes Artefakt hoch. Es
enthält die Test-DMG für Apple Silicon und `SHA256SUMS.txt`, ist aber kein
Release. In diesem öffentlichen Repository können es auch andere angemeldete
GitHub-Nutzer [herunterladen](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts).
Den Workflow daher nur für einen ausdrücklich zur Weitergabe vorgesehenen
Build manuell starten.

Vor einem Praxistest den Commit des Laufs mit dem vorgesehenen Commit
abgleichen. Danach ZIP entpacken und im selben Ordner prüfen:

```sh
shasum -a 256 -c SHA256SUMS.txt
```

Der Workflow prüft die Ad-hoc-Signatur, das Image und dessen Inhalt. Das
ersetzt weder einen Installationstest auf einem Mac noch die Notarisierung.

### Lokale Test-DMG

Für eine lokal geprüfte Test-DMG ohne Developer ID denselben Befehl mit
`--dmg` ausführen. Im neuen Ausgabeordner stehen zusätzlich
`Notch-Pilot-test.dmg` und `SHA256SUMS.txt`. Es wird nichts installiert,
geöffnet oder hochgeladen. Die Prüfsumme und die Ad-hoc-Signatur bestätigen
die Integrität, nicht die Freigabe durch Gatekeeper. Nach einem Browser-Download
kann macOS dieselbe App anders beurteilen. Verteile die Test-DMG daher
nicht als regulären Installer.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/build-local-app.sh --dmg "$HOME/Downloads"
```

`scripts/package-test-dmg.sh` übernimmt ein bereits gebautes und signiertes
`Notch-Pilot.app` mit der regulären Bundle-ID. Das Skript installiert nichts,
öffnet die App nicht und führt keine Netzwerkzugriffe aus:

```sh
bash scripts/package-test-dmg.sh /Pfad/zu/Notch-Pilot.app ./Notch-Pilot-test.dmg
```

Unter macOS 26 und neuer erzeugt `diskutil image` das Test-Image; ältere
macOS-Versionen nutzen `hdiutil`. Beim Einhängen prüft das Skript die App-Signatur, das Programmbinary
und den Verweis auf den Programme-Ordner. Eine Test-DMG ist keine signierte und
notarisierte öffentliche Distribution. Siehe [Apple: Paketierung für die Verteilung](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).
