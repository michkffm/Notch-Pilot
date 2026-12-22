# macOS-Testcheckliste

[English](macos-acceptance.en.md)

Diese Checkliste deckt ab, was der gehostete Build nicht prüfen kann. Teste
genau die Version, die verteilt werden soll. Notiere für jeden Schritt
**bestanden**, **fehlgeschlagen** oder **nicht getestet** sowie Commit,
macOS-Version und Prozessorarchitektur. Bei einer DMG gehören auch SHA-256 und
Downloadweg dazu. Keine privaten Dateien, Musikhistorien, Kalendereinträge oder
Bildschirmfotos davon in den Bericht aufnehmen.

## Lokalen Testbuild aus dem geprüften Commit vorbereiten

Für Finder, Musikwiedergabe und Siri kann ein frischer Xcode-Build aus dem
geprüften Quellstand verwendet werden. Nimm die vollständige Commit-ID aus
dem erfolgreichen GitHub-Actions-Lauf, nicht nur den Namen eines Branches.
Im lokalen Notch-Pilot-Checkout:

```sh
test_root="$(mktemp -d "${TMPDIR:-/tmp}/notch-acceptance.XXXXXXXX")" &&
snapshot="$(bash scripts/stage-acceptance-source.sh '<vollständige Commit-ID>' "$test_root")" &&
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  bash "$snapshot/scripts/build-local-app.sh" "$test_root"
```

Der erste Befehl für den Quellstand holt nichts aus dem Netz. Er exportiert
den vorhandenen Commit statt lokaler Änderungen und gleicht die Dateien mit
diesem Commit ab. Für den Build vollständiges
Xcode verwenden; es kann beim ersten Build die im Projekt hinterlegten
Abhängigkeiten beziehen. Verwende nur die ausgegebene App aus dem neuen
Ordner. Wenn schon eine andere Notch-Pilot-Instanz läuft, trenne die Tests
statt die laufende App ungefragt zu beenden. Nach dem Test nur den eigens
angelegten Testordner entfernen. Der lokale Build ersetzt Abschnitt 1 nicht.

## Testfenster schließen und aufräumen

Schließe nach jedem Test nur die Fenster und Tabs, die du dafür geöffnet hast.
Das gilt auch für Finder, Browser, Musik und Apple Kalender. Lass bereits
geöffnete Fenster und Apps unverändert; beende eine App nur, wenn du sie
eigens für den Test gestartet hast. Wirf nur das Test-Image aus und entferne
nur die eigens angelegten Testdateien und Ordner. Prüfe, dass keine
Testfenster oder Test-Images offen geblieben sind.

## 1. Browserdownload und Erststart

1. Lade die Test-DMG über den für die Verteilung vorgesehenen Link im Browser
   herunter. Prüfe die Prüfsumme vor dem Öffnen.
2. Öffne das Image im Finder. Versuche, die App direkt vom eingebundenen Image
   zu starten. Nichts installieren, Gatekeeper nicht umgehen und das
   Quarantäneattribut nicht entfernen. Halte getrennt fest, ob sich das Image
   einbinden und ob sich die App starten ließ. Blockiert macOS einen Schritt,
   notiere den Dialog und beende diesen Test.
3. Wenn die App startet, öffne ihr Menü. Prüfe einen kurzen Timer: Anzeige
   aktualisiert sich, Pause, Fortsetzen und Ablauf funktionieren. Wechsle
   zwischen System, Hell und Dunkel, stelle dann die ursprüngliche Auswahl
   wieder her. Beende die App und wirf das Image aus.

Ein erfolgreicher Cloud-Build, eine passende Prüfsumme oder der Start einer
Kopie ohne Quarantäne ersetzen den Test des Browserdownloads nicht.

### Menüleistensymbol getrennt prüfen

1. Starte nur die geprüfte Testkopie ohne Startargumente. Prüfe auf dem
   Hauptbildschirm zuerst das Symbol im Leerlauf. Falls es sichtbar ist,
   starte einen kurzen Testtimer und prüfe die Anzeige der Restzeit getrennt.
2. Ist kein Symbol sichtbar, prüfe die Tastaturbedienung separat. Mit
   [Ctrl+F8 oder Fn+Ctrl+F8](https://support.apple.com/de-de/102650#accessibility)
   zuerst den Fokus auf einem bekannten Statusmenü nachweisen. Nur wenn das
   klappt, nach dem Notch-Pilot-Eintrag suchen und prüfen, ob sich sein Fenster
   öffnen lässt. Wenn die Kontrolle nicht klappt oder der Fokus nicht
   beobachtbar ist, ist der Tastaturtest nicht auswertbar. Keine
   Systemeinstellungen ändern.
3. Das Timerfenster nach erneutem Öffnen der laufenden Test-App im Finder
   separat erfassen. Ein bedienbarer Finder-Timer oder ein per Tastatur
   geöffnetes Fenster beweist nicht, dass das Menüleistensymbol sichtbar war.

## 2. Finder und Dateiablage

1. Verwende zwei eigens angelegte Dateien gleichen Namens, etwa
   `Eins/Notiz.txt` und `Zwei/Notiz.txt`, mit unterschiedlichen Beispielinhalten
   sowie einen leeren Testordner. Öffne die **Dateiablage**. Ab macOS 15 öffne
   vor dem Wechsel zum Finder das separate Ablagefenster. Ohne Menüleistensymbol:
   Öffne dieselbe laufende Test-App im Finder erneut, während keine ihrer
   Fenster sichtbar sind. Klicke im Fenster **Notch-Pilot Timer** auf
   **Dateiablage**. Prüfe, dass ein separates Ablagefenster sichtbar wird.
   Für den separaten Starttest mit `--file-shelf` beende nur die Testinstanz
   und starte den Testbuild mit
   `open -a "/Pfad/zu/Notch-Pilot.app" --args --file-shelf`. Ab macOS 15
   soll das Ablagefenster direkt erscheinen. Ohne den Parameter soll der
   Start unverändert nur das Menüleistensymbol anzeigen. Läuft eine andere
   Instanz, lass sie offen und überspringe diesen Starttest.
2. Ziehe beide Dateien aus dem Finder auf die Ablage. Beide Verweise sollten
   mit unterschiedlichen Ordnerhinweisen erscheinen. Ziehe eine Datei
   nochmals hinein: Es sollte kein doppelter Eintrag entstehen. Ein leerer
   Ordner sollte nicht übernommen werden. Prüfe die Dateiauswahl separat;
   eine funktionierende Auswahl ersetzt den Zieh-Test nicht.
3. Öffne im Finder einen leeren Test-Zielordner auf demselben Volume wie die
   Quelldateien. Ziehe in der Ablage **am Dateinamen** in dieses Fenster,
   zunächst ohne Zusatztasten. Es soll genau eine Kopie mit dem richtigen
   Beispielinhalt entstehen; Original, zweites Original und beide Verweise
   bleiben erhalten. Prüfe Original und Kopie bei Bedarf mit SHA-256.
   Brich einen zweiten Ziehvorgang mit Escape ab: Es darf keine weitere
   Kopie entstehen und keine Zeile verschwinden. Wenn Finder die Datei nicht
   annimmt, markiere **Herausziehen** separat als fehlgeschlagen; der
   gehostete AppKit-Payload-Test ersetzt diesen Praxistest nicht.
4. Prüfe **Im Finder anzeigen** für beide Zeilen. Die passende Originaldatei
   soll ausgewählt, aber nicht geöffnet werden. Entferne einen Verweis; der
   Ordnerhinweis für die verbleibende Datei soll verschwinden. Leere die
   Ablage und prüfe, dass beide Originaldateien unverändert am ursprünglichen
   Ort geblieben sind.

Optional kannst du für Schritte 1–4 eigene Testdateien mit Umlaut,
Leerzeichen, Raute und Prozentzeichen erzeugen. Das Skript arbeitet nur mit
Wegwerfdateien und startet weder die App noch Finder:

```bash
fixture="$(python3 scripts/finder-shelf-fixture.py create)"
printf '%s\n' "$fixture"
python3 scripts/finder-shelf-fixture.py verify "$fixture" --expect none
```

Ziehe beide Dateien aus `one` und `two` in die Ablage, und versuche auch
`empty-folder`. Ziehe dann die Zeile aus `one` nach `destination`. Führe
`verify "$fixture" --expect one` danach, nach dem Abbruch und nach dem Leeren
der Ablage mit demselben Skript aus. Das prüft Dateinamen, Inhalte und Anzahl,
nicht die Gesten oder UI. Entferne am Schluss nur den neu erzeugten Testordner.

## 3. Musiksteuerung, Kurzbefehle und Siri

Teste nur, wenn die jeweilige Desktop-App bereits installiert und die Nutzung
freigegeben ist. Ändere keine Datenschutzeinstellungen nur für den Test.

- **Apple Music / Spotify:** Prüfe jeden Player separat mit bereits
  freigegebener, nicht persönlicher Test-Warteschlange. Ändere keine bestehende
  private Warteschlange.
  1. **Fortsetzen:** Der Player ist geöffnet und der Testtitel pausiert.
     Drücke die mittlere Taste einmal. Prüfe im Player, ob derselbe Titel
     hörbar an seiner pausierten Stelle weiterläuft. Drücke nochmals und
     prüfe, ob er pausiert. Teste anschließend Titel vor/zurück.
  2. **Kaltstart:** Nur wenn du den Player schließen darfst und er den
     Testtitel beibehält: Beende ihn, drücke die mittlere Taste einmal und
     prüfe, ob der Player öffnet und tatsächlich den Testtitel wiedergibt.
     Notiere App-Start, Befehlsantwort und hörbare Wiedergabe getrennt.
     Ohne beibehaltenen Testtitel ist dieser Wiedergabetest **nicht getestet**,
     nicht bestanden. Notch-Pilot darf keine fremden Titel auswählen.
  3. **Unklare Rückmeldung:** „Befehl gesendet. Wiedergabestatus nicht
     bestätigt.“ ist keine bestätigte Wiedergabe. Bei dieser Meldung oder
     einer Zeitüberschreitung prüfe zuerst den Player, bevor du die Taste
     erneut drückst.

  Die Automationsfreigabe gilt für das getestete Notch-Pilot-App-Paket,
  nicht für ein separates Testprogramm. Wenn erst eine Freigabe erteilt
  werden müsste, sende keinen Wiedergabebefehl, ändere nichts und markiere
  die Wiedergabe als **nicht getestet**. Beim optionalen Lautstärketest
  Ausgangswerte notieren, auf niedrigem Pegel nur den gewählten Regler
  testen und die ursprünglichen Werte wiederherstellen.
- **Kurzbefehle / Siri:** Suche im Aktionsbrowser von Kurzbefehle nach
  **Notch-Pilot**, nicht nach automatisch bereitgestellten App-Kurzbefehlen:
  [Diese werden auf macOS nicht unterstützt](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts).
  Wenn die Aktion fehlt, suche im selben Aktionsbrowser nach der eingebauten
  Aktion **Text**. Wird **Text** gefunden, notiere „Suche funktioniert;
  Notch-Pilot-Aktion nicht sichtbar“. Fehlt auch **Text**, ist die Suche
  nicht als Positivkontrolle bestätigt. In beiden Fällen keinen Sprachbefehl
  wiederholen und keine Siri-Einstellungen ändern.
  1. **Leerlauf:** Lege mit Freigabe einen eigenen Testkurzbefehl **Pilot Restzeit**
     mit **Notch-Pilot-Restzeit abfragen** an. Beim manuellen Start soll er den Leerlauf
     melden. Erst wenn das klappt, teste den Namen per Sprache bei bereits
     eingerichtetem Siri. Eine allgemeine Siri-Frage dient als Kontrolle.
  2. **Timer:** Verwende eigene Testkurzbefehle mit den Aktionen zum Starten
     (zwei Minuten), Pausieren, Fortsetzen und Abbrechen. Im separaten Testbuild
     muss die Anzeige entsprechend laufen, stehen bleiben, weiterlaufen und
     schließlich in den Leerlauf zurückkehren. Brich nur den Testtimer ab.
  3. **Stoppuhr:** Verwende eigene Testkurzbefehle zum Starten, zum Erfassen
     einer Runde und zum Stoppen. Genau eine Testrunde soll erscheinen und
     die Zeit stehen bleiben.

  Notiere Auffindbarkeit der Aktion, manuellen Lauf und gesprochenen Aufruf
  getrennt. Getipptes Siri zählt nicht als Sprachtest. Fokus steht in Abschnitt 5.


## 4. Fokus-Timer

1. Öffne **Timer**, ohne das Feld für eine eigene Dauer aufzuklappen. Starte
   **Fokus 25/5 starten**. Prüfe **Fokusphase**, die Anzeige **25:00** beim
   Start und Block 1 von 4. Schließe und öffne das Menü: Die Zeit läuft weiter.
2. Pausiere, warte ein paar Sekunden und prüfe, dass dieselbe Restzeit stehen
   bleibt. Setze fort und brich anschließend ab. Ein neuer Fokusstart muss
   wieder bei Block 1 beginnen.
3. Wenn Zeit für einen vollständigen Test ist, starte eine neue Sitzung und
   prüfe nach 25 Minuten die fünfminütige Pause und danach den zweiten
   Fokusblock. Nach Block 4 muss **Fokus beendet** ohne weitere Pause
   erscheinen. Nicht beobachtete Übergänge als **nicht getestet** notieren.

## 5. Fokus über Kurzbefehle und Siri

1. Erstelle in Kurzbefehle einen Testkurzbefehl **Pilot Fokus** mit der
   Notch-Pilot-Aktion **Fokus 25/5 starten**. Starte ihn bei geschlossenem Notch-Pilot-Menü und
   prüfe beim Öffnen, ob Block 1 läuft.
2. Führe dieselbe Aktion erneut aus, einmal bei laufendem und einmal bei
   pausiertem Fokus-Timer. Beide Aufrufe sollen den Start ablehnen. Der
   laufende Countdown darf nicht neu beginnen; der pausierte Wert muss
   unverändert bleiben. Brich die Sitzung anschließend ab.
3. Teste Siri getrennt und nur, wenn Siri bereits eingerichtet ist. Sage
   „Pilot Fokus“. Notiere getrennt, ob die App-Aktion
   sichtbar war, in Kurzbefehle lief und per Sprache ausgelöst werden konnte.
   Brich danach nur den Testtimer ab.

## 6. Kompakte Notch-Vorschau

Mit einem lokalen Testbuild prüfen, der den Menüpunkt enthält. Die veröffentlichte
Alpha kann älter sein. Keine Bildschirmfreigabe, Bedienungshilfen-Freigabe oder
Änderung der Displayeinstellungen ist für diesen Test nötig.

1. Auf einem Mac mit Notch am Hauptbildschirm Notch-Pilot öffnen. Das Menüleistenfenster soll beim Start keine Vorschau zeigen.
2. Im Zahnradmenü **Notch-Vorschau anzeigen** auswählen. Die Vorschau soll mittig unter dem Kameragehäuse erscheinen, ohne Kamera oder Menüleiste zu verdecken.
3. Nach dem Öffnen in einem leeren Testfenster unter der Vorschau klicken. Der Klick soll beim Testfenster ankommen; die Vorschau darf nicht aktiv werden.
4. Die Vorschau soll etwa sechs Sekunden nach dem Öffnen verschwinden. Ist bereits ein zweiter Schreibtisch vorhanden, Vorschau erneut öffnen und vor Ablauf wechseln. Beim Zurückwechseln darf die alte Vorschau nicht wieder erscheinen.
5. Falls bereits ein Hauptbildschirm ohne Notch verfügbar ist, denselben Menüpunkt dort testen. Erwartet: kurzer Hinweis im Menü, kein Fenster auf einem anderen Bildschirm. Displays nicht eigens für den Test umstellen.

Die Platzierung und das automatische Schließen lassen sich separat prüfen.
Erst wenn Schritt 2 in der vollständigen App gelingt, ist auch der Weg über
das Zahnradmenü abgenommen.

### Live-Countdown getrennt prüfen

1. Einen kurzen Testtimer starten und im Finder-Timerfenster oder im Zahnradmenü
   des Dashboards **Timer an der Notch anzeigen** wählen. Die Anzeige soll unter
   der Notch erscheinen und die aktuelle Restzeit zeigen.
2. Nur das Timerfenster schließen und mindestens zehn Sekunden beobachten:
   die Anzeige soll sichtbar bleiben und mit der tatsächlichen Restzeit weiterlaufen.
3. Dieselbe App im Finder erneut öffnen, während nur die Anzeige sichtbar ist.
   Pause und Fortsetzen prüfen; die Anzeige soll den passenden Zustand zeigen.
4. **Notch-Anzeige ausblenden** wählen und das Verschwinden prüfen. Wieder
   einblenden, dann den Timer abbrechen; die Anzeige soll erneut verschwinden.
   Separat den Ablauf eines kurzen Timers prüfen. Falls bereits ein zweiter
   Schreibtisch oder ein anderer Hauptbildschirm verfügbar ist, den Wechsel
   getrennt prüfen, ohne die Systemeinstellungen zu ändern.

Ein sichtbarer Live-Countdown bestätigt nicht das native Menüleistensymbol.
Die einzelnen Sicht- und Bedienprüfungen getrennt protokollieren.

Alternativ kannst du ab macOS 15 das unveränderte Dashboard per
`open -a "/Pfad/zu/Notch-Pilot.app" --args --dashboard` als normales Fenster
starten. Beende vorher nur eine laufende Testinstanz. Läuft eine andere
Instanz, überspringe diesen Starttest. Das prüft das Zahnradmenü ohne den
Klick auf das Menüleistensymbol. Der normale Start öffnet kein Dashboard-Fenster.

Das Dashboard lässt sich ab macOS 15 aus dem Menüleistenfenster auch über
**Zahnrad → Dashboard als Fenster öffnen** öffnen. Den Punkt zweimal
aufrufen: Das vorhandene Fenster soll nach vorn kommen, ohne eine zweite
Kopie oder einen zweiten Timer zu erzeugen.

## 7. Akkustand auf dem Gerät

1. Öffne das Menü auf einem MacBook. Vergleiche Prozentwert und Zustand mit
   der macOS-Akkuanzeige. Ein gerundeter Wert von 100 % genügt allein nicht
   als Nachweis, dass der Akku voll ist.
2. Schließe bei geöffnetem Menü das vorhandene Ladegerät an und ziehe es
   wieder ab. Die Anzeige soll ohne erneutes Öffnen wechseln. Prüfe nur
   tatsächlich beobachtete Zustände: **Wird geladen**, **Am Netz · lädt
   nicht**, **Voll geladen · am Netz** und Akkubetrieb. War die Batterie
   bereits voll, soll sie nach dem Abziehen weiterhin als voll erkennbar sein,
   aber nicht mehr als am Netz.
3. Notiere nicht beobachtete Zustände als **nicht getestet**. Entlade den
   Akku nicht eigens und ändere keine Ladeeinstellungen. Auf einem Mac ohne
   internen Akku sollte kein Akkustand eines externen Geräts erscheinen.

## 8. Zwischenablage: Pause, Neustart und Export

Nur in einer bereits verfügbaren, separaten macOS-Testumgebung mit
synthetischem Inhalt prüfen, nicht mit dem Arbeitsverlauf. Die
Zwischenablage ist systemweit. Keine neue macOS-Berechtigung erteilen oder
private Inhalte kopieren, lesen oder exportieren. Wenn ein Dialog eine
Berechtigung verlangt, diesen Teil als **nicht getestet** notieren.

1. Bei ausgeschalteter Aufzeichnung `Probe vor Aktivierung` kopieren. Dann
   in Notch-Pilot **Aktivieren**. Die alte Probe darf nicht im Verlauf
   erscheinen.
2. `Probe A` kopieren und warten, bis sie angezeigt wird. Danach `Probe B`
   kopieren, ebenfalls den Eintrag abwarten und die Aufzeichnung pausieren.
   `Probe bei Pause` kopieren: Sie darf auch nach erneutem Aktivieren nicht
   erscheinen. Vor dem Beenden wieder pausieren.
3. Die Test-App beenden und neu öffnen. A und B sollen erhalten sein. Die
   Aufzeichnung soll aus bleiben; keine Probe aus der Pause nachtragen.
4. Nur A auswählen und über **Speichern …** in einen lokalen Testordner
   exportieren. Die Datei darf nur A enthalten. Einen zweiten Export
   abbrechen: keine neue Datei. Danach nur A aus dem Verlauf löschen und
   prüfen, dass B bleibt. Nur die eigens angelegten Testdateien entfernen.

Der Neustart prüft die tatsächliche Wiederherstellung. Die Prüfung
abgelaufener Auswahlen erfolgt separat in den automatischen Tests, ohne die
Systemuhr oder die Aufbewahrungsfrist zu verändern.

### Verweigerter Zugriff (ab macOS 15.4)

Diesen Teil nur mit dem aktuellen Testbuild und der oben beschriebenen
isolierten Umgebung prüfen. Ist der Zugriff für die Test-App bereits
verweigert, **Aktivieren** wählen. Die Aufzeichnung muss aus bleiben
und den Hinweis „macOS verweigert Notch-Pilot den Zugriff auf die
Zwischenablage.“ anzeigen.

Den Wechsel während der Aufzeichnung nur prüfen, wenn die isolierte
Testumgebung bereits einen kontrollierten Wechsel von erlaubt zu
verweigert vorsieht. Lass die Aufzeichnung nach **Probe A** aktiv.
Nach dem Wechsel nichts Neues kopieren. Die Anzeige soll von
**Pausieren** auf **Aktivieren** wechseln und den Hinweis auf den
verweigerten Zugriff zeigen. **Probe A** muss im Verlauf bleiben.
Notiere Aktivierung bei verweigertem Zugriff und den Wechsel getrennt.
Ist einer der Zustände nicht verfügbar, markiere ihn als **nicht
getestet**. Ändere keine persönlichen Berechtigungen.

## 9. Kalender: Änderungen in Apple Kalender

Nur in einem bereits verfügbaren macOS-Testkonto mit ausschließlich
Testdaten und bereits freigegebenem Kalenderzugriff prüfen. Verwende den
aktuellen App-Build und einen lokalen Testkalender. Keine Freigaben ändern
und keine privaten Kalender, Accounts oder Synchronisierung einrichten.

1. Lege in Apple Kalender mehrere Beispieltermine für heute (noch nicht
   beendet) oder morgen an. Öffne in Notch-Pilot **Zahnrad → Kalender** und
   prüfe, ob die Probetermine sichtbar sind. Scrolle zu einem Eintrag und
   merke dir seine Position.
2. Lass die Ansicht offen und ändere in Apple Kalender nur den Titel
   dieses Beispieltermins. Falls das Menü beim App-Wechsel schließt, nutze
   ab macOS 15 **Dashboard als Fenster öffnen** und wiederhole dort die
   Änderung mit einem anderen Testtitel. Ohne erneutes Öffnen soll der neue
   Titel erscheinen. Die Liste soll nicht
   durch eine Ladeanzeige ersetzt werden oder an den Anfang springen.
   Wenn die Ansicht beim Wechsel dennoch schließt, ist dieser Schritt
   **nicht getestet**.
3. Schließe die Kalenderansicht, ändere den Testtitel erneut und öffne sie
   wieder. Erwartet: der neueste Titel, nicht der Stand vor dem Schließen.
   Notiere das Ergebnis getrennt von der Aktualisierung bei offener Ansicht.
4. Entferne nur die für diesen Test angelegten Termine. Keine privaten
   Kalendereinträge, Bilder oder Berechtigungsdaten in den Bericht aufnehmen.

Ein Test mit künstlichen Benachrichtigungen bestätigt nicht, dass die
geöffnete Ansicht Änderungen aus Apple Kalender übernimmt.

## 10. Schnellübersetzung auf dem Gerät

Nimm den aktuellen Testbuild und ab macOS 15 ein Testkonto, in dem Deutsch
und Englisch für die Übersetzung schon verfügbar sind. Nur Beispieltext
eintippen. Wenn macOS Sprachdateien herunterladen will, brich den Dialog
ab und notiere die betroffene Sprachrichtung als **nicht getestet**. Keine
Systemeinstellungen oder persönlichen Inhalte für den Test verwenden.

1. Öffne **Zahnrad → Schnellübersetzung**. Klicke bei leerem Feld auf
   **Übersetzen**: Es soll ein Hinweis erscheinen, kein Ergebnis. Wähle
   Deutsch → Englisch, tippe `Der Zug fährt um neun Uhr ab.` ein und
   übersetze. Prüfe, dass das englische Ergebnis Zug und Uhrzeit wiedergibt.
2. Wähle **Sprachen tauschen**. Die Auswahl soll auf Englisch → Deutsch
   wechseln und das alte Ergebnis verschwinden. Ersetze den Eingabetext
   durch `The train leaves at nine o'clock.` und übersetze erneut.
3. Wenn **Abbrechen** bei einer laufenden Anfrage erreichbar ist, klicke es
   und warte kurz. Das abgebrochene Ergebnis darf nicht nachträglich
   erscheinen; eine neue Anfrage muss möglich sein. Ist die Übersetzung zu
   schnell, notiere den Abbruch als **nicht getestet**.
4. Schließe das Fenster mit sichtbarem Beispieltext und Ergebnis und öffne
   es erneut. Sprachauswahl bleibt, Eingabe und Ergebnis sind leer.
5. Nur mit isolierter Zwischenablage: Aktiviere den Verlauf wie in
   Abschnitt 8, übersetze den Beispieltext und wähle **Übersetzung
   kopieren**. Prüfe per Einfügen in ein leeres Testdokument, dass das
   Ergebnis kopiert wurde, aber nicht im Verlauf erscheint. Pausiere die
   Aufzeichnung danach. Ohne isolierte Zwischenablage als **nicht getestet**
   markieren.

Ist macOS 14 bereits verfügbar, prüfe dort separat: Das Menü zeigt
**Schnellübersetzung ab macOS 15**, ohne ein Übersetzungsfenster zu öffnen.
Ein erfolgreicher Test der Texteingabe ersetzt keine echte Übersetzung.

## 11. Phasenwechsel in HIIT und Tabata

Verwende einen Testbuild, der **Vorherige Phase** und **Nächste Phase**
enthält. Belasse die vorhandenen Trainingsvorgaben. Starte nur einen neuen
Testlauf, wenn kein eigener Timer und kein eigenes Training läuft.

1. Öffne **HIIT** und wähle **Training starten**. In der ersten Phase muss
   **Vorherige Phase** deaktiviert sein. Wenn du die erste Phase verpasst,
   notiere diesen Punkt als **nicht getestet**.
2. Pausiere, solange **Nächste Phase** verfügbar ist, und wechsle zur
   nächsten Phase. Der Phasenname, die Runde und **Danach** müssen zum Plan
   passen. Die Anzeige soll mit der vollen Dauer der neuen Phase stehen
   bleiben. Warte zwei Sekunden: Sie darf nicht weiterlaufen. Wechsle mit
   **Vorherige Phase** zurück und prüfe dieselben Punkte.
3. Wähle **Fortsetzen** und prüfe, dass die angezeigte Zeit wieder abnimmt.
   Erreichst du die letzte Phase, muss **Nächste Phase** deaktiviert sein.
   Brich nur den Testlauf mit **Abbrechen** ab.
4. Wiederhole den Test in **Tabata**. Notiere HIIT, Tabata und nicht
   erreichte Grenzen getrennt. Die automatisierten Tests bestätigen
   die Zeitlogik, nicht die Bedienung der Tasten im Menü.
