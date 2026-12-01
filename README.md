# Daymark

Daymark ist eine native Mac-App für Gewohnheiten, einen kurzen täglichen Check-in und dein Tagebuch. Die Idee ist ein Tagesblatt, das du in wenigen Minuten ausfüllen kannst und später im Kalender wiederfindest.

## Ein Blick in die App

| Wochenrückblick | Tagebuchsuche |
| --- | --- |
| [![Wochenrückblick mit sieben Tagen, Gewohnheitszielen, Ruhetagen und einem Vorsatz](docs/screenshots/wochenrueckblick.png)](docs/screenshots/wochenrueckblick.png) | [![Tagebuchsuche nach Spaziergang mit Datumsfilter und passenden Einträgen](docs/screenshots/tagebuchsuche.png)](docs/screenshots/tagebuchsuche.png) |

Die Screenshots zeigen Beispieldaten. Klick auf ein Bild, um es in voller Größe zu sehen.

<details>
<summary>Tagesblatt und Check-in ansehen</summary>

| Tagesblatt | Check-in |
| --- | --- |
| [![Wochenband mit Fortschritt und Ja- und Nein-Schaltflächen für Gewohnheiten](docs/screenshots/tagesblatt.png)](docs/screenshots/tagesblatt.png) | [![Fünf Check-in-Fragen mit einer Antwortskala von 1 bis 6](docs/screenshots/check-in.png)](docs/screenshots/check-in.png) |

</details>

## Was du mit Daymark machen kannst

- **Gewohnheiten verfolgen.** Lege tägliche Gewohnheiten, feste Wochentage oder flexible Wochenziele an. Das Wochenband zeigt deine Antworten, geplante Ruhetage, den Fortschritt zum Wochenziel und deine Serie.
- **Kurz einchecken.** Wähle deine Stimmung in der Menüleiste. Die übrigen Fragen sind freiwillig. Mit **Für heute fertig** schließt du den Check-in ab und pausierst die übrigen Erinnerungen für diesen Tag.
- **Tagebuch schreiben oder diktieren.** Getippter Text wird automatisch gespeichert. Beim Diktieren kannst du die deutsche Transkription vor dem Übernehmen prüfen. Dafür braucht Daymark Zugriff auf dein Mikrofon und lokale deutsche Spracherkennung.
- **Frühere Tage öffnen.** Im Verlauf findest du deine Einträge im Kalender. Suche dein Tagebuch nach Text oder Datum und exportiere alle Einträge oder deine Treffer als Markdown.
- **Auf die Woche zurückblicken.** Der Wochenrückblick zeigt sieben Tage, erreichte Gewohnheitsziele und Platz für einen Vorsatz. Über die kommenden Tage kannst du Ruhetage planen.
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

Bei täglichen Gewohnheiten und festen Wochentagen zählen aufeinanderfolgende Ja-Antworten an geplanten Tagen. Ein Ruhetag unterbricht diese Serie nicht. Bei einem flexiblen Wochenziel bleibt die eingestellte Anzahl maßgeblich. Die Woche beginnt am Montag.

Daymark startet mit einer hellen Oberfläche. Unter **Daymark → Einstellungen** kannst du „Dunkel“ oder „Wie macOS“ wählen und den Menüleistenstatus ein- oder ausblenden. Das Menü bleibt verfügbar, solange die App läuft, auch bei geschlossenem Fenster.

Im Tab **Erinnerungen** kannst du mehrere tägliche Uhrzeiten einstellen, die nächste geplante Mitteilung sehen und eine Testmitteilung auslösen. Wenn macOS die Mitteilungen blockiert, führt Daymark dich zu den passenden Systemeinstellungen. Über **Check-in wieder öffnen** kannst du den Tagesabschluss rückgängig machen.

Für den **Autostart** lege die App dauerhaft im Ordner „Programme“ ab und öffne sie einmal von dort. Daymark meldet sich beim Start als Anmeldeobjekt an. Den Autostart kannst du in den Daymark-Einstellungen ausschalten. Je nach Systemeinstellung musst du ihn in macOS freigeben.

Im Tab **Avatar** kannst du dir eine kleine Illustration für die Seitenleiste erzeugen. Das passiert direkt auf deinem Mac.

## Lokale Daten

Daymark speichert Gewohnheiten, Antworten, Wochenvorsätze und Tagebuchtexte in `~/Library/Application Support/Daymark/eintraege.json`. Unter **Einstellungen → Daten** kannst du eine JSON-Sicherung speichern oder eine Sicherung zur Wiederherstellung öffnen. Die Vorschau zeigt, was ergänzt wird. Bei Konflikten bleiben vorhandene Angaben erhalten. Daymark liest dabei auch Sicherungen aus Version 0.4.

Die App benötigt kein Konto. Die Diktierfunktion verarbeitet Audio auf dem Mac und legt keine Audiodateien ab.

## Technik

Die Oberfläche nutzt SwiftUI und AppKit. Der Sonnenaufgang und das Check-in-Häkchen werden mit dem LottieFiles-Renderer vorbereitet und in Daymark als transparente Animationen abgespielt. Wenn in macOS „Bewegung reduzieren“ aktiv ist, zeigt Daymark Standbilder.

Details zu den Motiven sowie die Herkunft und Lizenz des Players stehen in den [Animationshinweisen](Resources/Animations/README.md).
