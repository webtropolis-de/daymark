# Daymark

Daymark ist eine native Mac-App für Gewohnheiten, einen kurzen täglichen Check-in und dein Tagebuch. Die Idee ist ein Tagesblatt, das du in wenigen Minuten ausfüllen kannst und später im Kalender wiederfindest.

## Ein Blick in die App

| Tagesblatt | Check-in |
| --- | --- |
| [![Wochenband mit Fortschritt und Ja- und Nein-Schaltflächen für Gewohnheiten](docs/screenshots/tagesblatt.png)](docs/screenshots/tagesblatt.png) | [![Fünf Check-in-Fragen mit einer Antwortskala von 1 bis 6](docs/screenshots/check-in.png)](docs/screenshots/check-in.png) |

Beide Screenshots zeigen Beispieldaten. Klick auf ein Bild, um es in voller Größe zu sehen.

## Was du mit Daymark machen kannst

- **Gewohnheiten verfolgen.** Lege tägliche Gewohnheiten oder Wochenziele an, zum Beispiel dreimal Sport pro Woche. Antworte täglich mit Ja oder Nein. Das Wochenband zeigt deine Antworten, den Fortschritt zum Wochenziel und deine Serie.
- **Kurz einchecken.** Beantworte bis zu fünf freiwillige Fragen zu Stimmung, Energie und deinem Befinden auf einer Skala von 1 bis 6. Der Check-in dauert etwa 30 Sekunden.
- **Tagebuch schreiben oder diktieren.** Getippter Text wird automatisch gespeichert. Beim Diktieren kannst du die deutsche Transkription vor dem Übernehmen prüfen. Dafür braucht Daymark Zugriff auf dein Mikrofon und lokale deutsche Spracherkennung.
- **Frühere Tage öffnen.** Im Kalender findest du Gewohnheiten, Check-ins und Tagebucheinträge nach Datum. Du kannst Einträge nachlesen und ergänzen.
- **Die Statistik ansehen.** Vergleiche Gewohnheiten und Check-in-Antworten über 7, 30 oder 90 Tage und sieh, an wie vielen Tagen du Tagebuch geschrieben hast.
- **Den Tagesstatus in der Menüleiste sehen.** Die Sonne rechts oben zeigt, wie viele Antworten noch offen sind. Über das Menü kommst du direkt zum Tagesblatt, zum Check-in oder zum Tagebuch.

## Lokal bauen und starten

Daymark benötigt **macOS 14 oder neuer** und zum Bauen ein macOS-SDK mit **Swift 6**. Der Build erstellt die App für die Architektur deines Macs.

```sh
git clone https://github.com/webtropolis-de/daymark.git
cd daymark
./scripts/build.sh --run
```

Mit `./scripts/build.sh` baust du die App, ohne sie zu öffnen. Die Ergebnisse liegen unter `build/Daymark.app` und `build/Daymark.zip`.

## Bedienung

Bei täglichen Gewohnheiten zählen aufeinanderfolgende Ja-Tage. Bei einem Wochenziel zählen aufeinanderfolgende Wochen, in denen du dein Ziel erreicht hast. Die Woche beginnt am Montag. Ein offener aktueller Tag oder eine laufende Woche lässt die vorige Serie bestehen.

Daymark startet mit einer hellen Oberfläche. Unter **Daymark → Einstellungen** kannst du „Dunkel“ oder „Wie macOS“ wählen und den Menüleistenstatus ein- oder ausblenden. Das Menü bleibt verfügbar, solange die App läuft, auch bei geschlossenem Fenster.

Im Tab **Erinnerungen** kannst du mehrere tägliche Uhrzeiten für denselben Check-in einstellen. Ein Klick auf eine Mitteilung öffnet den heutigen Check-in. Wenn macOS die Mitteilungen blockiert, führt Daymark dich zu den passenden Systemeinstellungen.

Für den **Autostart** lege die App dauerhaft im Ordner „Programme“ ab und öffne sie einmal von dort. Daymark meldet sich beim Start als Anmeldeobjekt an. Den Autostart kannst du in den Daymark-Einstellungen ausschalten. Je nach Systemeinstellung musst du ihn in macOS freigeben.

Im Tab **Avatar** kannst du dir eine kleine Illustration für die Seitenleiste erzeugen. Das passiert direkt auf deinem Mac.

## Lokale Daten

Daymark speichert Gewohnheiten, Antworten und Tagebuchtexte in `~/Library/Application Support/Daymark/eintraege.json`. Eine Kopie dieser Datei genügt als Sicherung. Die App benötigt kein Konto. Die Diktierfunktion verarbeitet Audio auf dem Mac und legt keine Audiodateien ab.

## Technik

Die Oberfläche nutzt SwiftUI und AppKit. Der Sonnenaufgang und das Check-in-Häkchen werden mit dem LottieFiles-Renderer vorbereitet und in Daymark als transparente Animationen abgespielt. Wenn in macOS „Bewegung reduzieren“ aktiv ist, zeigt Daymark Standbilder.

Details zu den Motiven sowie die Herkunft und Lizenz des Players stehen in den [Animationshinweisen](Resources/Animations/README.md).
