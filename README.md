# tempo, tempo – fit in Formen

tempo, tempo ist ein interaktives Latein-Lernspiel für Verbformen, Substantivdeklinationen und Relativpronomen. Das Spiel verbindet eine drehbare Lernscheibe mit Übungen, direkter Formbestimmung, einem Shop und dem Aufbau antiker Städte.

## Das Spiel

- **Üben:** Übersetze deutsche Vorgaben ins Lateinische oder bestimme die gesuchte Form. Richtige Antworten werden farblich nach Stamm, Tempuszeichen und Endung hervorgehoben.
- **Lernscheibe:** Wähle Wort und Tempus beziehungsweise Kasus, indem du einen Ring ziehst oder direkt auf einen Ringabschnitt tippst. Formen lassen sich aufdecken und vorlesen.
- **Wortarten:** Wechsle zwischen Verben, Substantiven und *qui, quae, quod*. Die Substantiv- und Relativpronomenräder üben Kasus und Numerus.
- **Fortschritt:** Verdiene Asse, schalte Räder und Designs frei und sammle in der Rangliste Punkte mit deiner Klasse. Getippte Formen bringen mehr Asse als das Finden einer Form auf dem Rad.
- **Städte:** Investiere Assen in Bauplätze, errichte Wohnhäuser und Wahrzeichen und verdiene Gloria für besondere Designs. Wähle zuerst einen Bauplatz; danach legst du fest, wie viele Materialien du dort einsetzen möchtest.
- **Weitere Bereiche:** Lege eigene Verben an, ändere die appweite Farbwelt, sieh dir Downloads an oder nutze die Hilfe. Die Oberfläche passt sich an Mobilgeräte und große Bildschirme an.

Die Bedienung ist auf Deutsch; lateinische Formen werden mit Längenstrichen angezeigt. Der Spielstand und Shop-Besitz werden lokal im Browser gespeichert. Ranglisten- und Stadtdaten werden für angemeldete Klassen auf dem gemeinsamen Server synchronisiert.

## Spielinhalte

### Städte und Belohnungen

Im Reiter **Städte** führt die Reise durch **Rom**, **Trier** und **Verona**. Wähle zuerst einen freien Bauplatz auf der Karte oder in der Liste, gib dann 1 bis 100 Materialien ein und setze sie ein. Jedes Material kostet 4 Asse; 20 Materialien ergeben ein Haus. Fertige Häuser geben je 1 Gloria. Wahrzeichen werden mit Materialien gebaut und kosten bei Fertigstellung zusätzlich 5 Gloria. Häuser erzeugen je 1 As Steuer pro Stunde, solange die Seite sichtbar geöffnet ist. Nach Fertigstellung der fünf Wahrzeichen wird die nächste Stadt freigeschaltet; für das letzte Wahrzeichen sind 80 Häuser erforderlich. Die schematischen Karten haben Norden oben, eigene Flussläufe für jede Stadt und orientieren sich an der Lage der antiken Bauwerke. Die anklickbaren Symbole sind per Legende in Wohnviertel und Wahrzeichen unterteilt.

### Shop und Rangliste

Richtige eingetippte Formen bringen 8 Asse mit Längenstrichen beziehungsweise 6 ohne; eine Form auf der Scheibe zu finden bringt 2. Der Shop enthält zusätzliche Räder und appweite Designs; das Aureum-Design kostet 1 Gloria. Neue Ranglistenkonten beginnen ohne übertragenes Guthaben, bestehende Konten behalten ihren synchronisierten Punktestand und Kontostand. Shop-Käufe und Ausrüstung werden lokal im Browser gespeichert und sind nicht zwischen Geräten synchronisiert.

### Lernen und Bedienung

Verbformen werden mit Längenstrichen angezeigt und nach Stamm, Bindevokal, Tempuszeichen, Endung und Perfektzeichen farblich hervorgehoben. Substantivübungen decken alle fünf Deklinationen mit Kasus und Numerus ab; das Relativpronomenrad übt *qui, quae, quod*. Beim Bestimmen einer lateinischen Form werden Tempus, Person und Kasus nicht vorab verraten. Die aktuelle Aufgabe steht über dem Rad. Nach einer richtigen Antwort beginnt nach kurzer Rückmeldung automatisch die nächste Übung. Die Bereiche sind über das Hamburger-Menü erreichbar; Browser-Zurück und -Vorwärts wechseln zwischen den zuletzt geöffneten Bereichen.

## Entwicklung und Betrieb

### Downloads und Nightly-Builds

Der Reiter **Downloads** verlinkt auf die Nightly-Veröffentlichung. Bei jedem Push auf `main` baut GitHub Actions die Android-APK, das portable Windows-Paket, das Linux-TAR.GZ, die macOS-App und ein iOS-Simulatorpaket und aktualisiert das GitHub-Release `nightly`. Die Nightly-Dateien sind Entwicklungsstände und keine stabilen Versionen. Das Windows-ZIP enthält die EXE samt Laufzeitdateien; das Linux-Paket muss nach dem Entpacken mit `./tempo_tempo` gestartet werden. Das macOS-Paket ist nicht notarisiert. Das iOS-Paket ist unsigniert und ausschließlich für Simulatoren, nicht für echte iPhones.

Für die signierte Android-APK benötigt der Nightly-Workflow einen außerhalb des Repositories gespeicherten Upload-Keystore sowie die entsprechenden GitHub-Actions-Secrets. Keystore oder Passwörter niemals einchecken; ohne die Secrets wird kein neues Android-Paket veröffentlicht.

### Lokal entwickeln

Voraussetzung ist das Flutter-SDK (Flutter 3.50.0 / Dart 3.14.0) und Node.js. Die Flutter-Web-App kann separat gestartet werden:

```sh
flutter pub get
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8000
```

In VS Code ist derselbe Startbefehl als Aufgabe **Flutter Web (Port 8000)** verfügbar. Nicht `web/index.html` direkt mit einem statischen Dateiserver öffnen: `flutter_bootstrap.js` wird beim Flutter-Lauf beziehungsweise Build erzeugt und liegt nicht im Quellordner `web/`. Falls Port 8000 bereits belegt ist, den dort laufenden statischen Server zuerst in seinem Terminal beenden. Für die veröffentlichungsnahe Vorschau mit Worker-API und lokaler D1-Datenbank zuerst die Web-App bauen und Wrangler starten:

```sh
flutter build web
npx wrangler dev
```

Die kombinierte Vorschau ist normalerweise unter `http://localhost:8787` erreichbar. Das lokale D1-Schema kann einmalig geladen werden:

```sh
npx wrangler d1 execute tempo-lb --local --file=./schema.sql
```

Wenn eine Datenbank bereits mit dem vorherigen Schema läuft, einmalig die Stadterweiterung einspielen:

```sh
npx wrangler d1 execute tempo-lb --local --file=./migrations/0002_city.sql
npx wrangler d1 execute tempo-lb --local --file=./migrations/0003_city_sites.sql
npx wrangler d1 execute tempo-lb --local --file=./migrations/0004_wallet_balance.sql
```

Bei einer Datenbank, auf der die erste Rom-Version schon läuft, die Migrationen `0003_city_sites.sql` und `0004_wallet_balance.sql` ausführen. Die Migrationen sind jeweils einmal pro Datenbank auszuführen. Neu angelegte Datenbanken erhalten alle Spalten direkt über `schema.sql`.

### Selber hosten (optional)

Das Spiel kann auch ohne eigene Installation direkt über die veröffentlichten Downloads gespielt werden. Für eine eigene Webveröffentlichung werden ein Cloudflare-Konto und eine Anmeldung bei Wrangler benötigt:

```sh
npx wrangler login
npx wrangler d1 execute tempo-lb --remote --file=./schema.sql
npx wrangler deploy
```

Die D1-Datenbank `tempo-lb` ist bereits in `wrangler.toml` konfiguriert. Für eine neue Cloudflare-Umgebung zuerst eine D1-Datenbank anlegen und deren `database_id` dort eintragen:

```sh
npx wrangler d1 create tempo-lb
```

`wrangler deploy` veröffentlicht den Worker und das zuvor gebaute Flutter-Web-Frontend aus `build/web/`. Der GitHub-Action-Workflow installiert Flutter, analysiert und testet den Dart-Code und erstellt den Web-Build, bevor er Wrangler deployt. Eine eigene Domain lässt sich im Cloudflare-Dashboard unter **Workers & Pages → tempo-tempo → Settings → Domains & Routes** hinzufügen. Frontend und APIs (`/api/lb`, `/api/city`) laufen auf derselben Domain; CORS ist nicht erforderlich.

Wohnviertel und Sonderbauten werden in `city_sites` gespeichert. Bestehende Spielstände aus der bisherigen Rom-Version werden beim ersten Stadt-API-Aufruf automatisch als Rom übernommen. Für bestehende Datenbanken die noch nicht ausgeführten Migrationen der Reihe nach anwenden:

```sh
npx wrangler d1 execute tempo-lb --remote --file=./migrations/0002_city.sql
npx wrangler d1 execute tempo-lb --remote --file=./migrations/0003_city_sites.sql
npx wrangler d1 execute tempo-lb --remote --file=./migrations/0004_wallet_balance.sql
```

Die Wallet-Migration ergänzt das verfügbare Guthaben aus dem Gesamtverdienst abzüglich der bereits investierten Stadtmaterialien. Frühere Shop-Ausgaben sind in alten Datenbanken nicht erfasst und können dabei nicht rekonstruiert werden. Die Migration vor dem Deploy des aktualisierten Workers ausführen. Wenn die Datenbank bereits `0003_city_sites.sql` enthält, nur `0004_wallet_balance.sql` ausführen; abgeschlossene Migrationen nicht wiederholen.

### Projektdateien

- `worker.js`: Worker-Endpunkte für Rangliste und Stadtbau
- `schema.sql`: D1-Schema
- `migrations/0002_city.sql`: einmalige Migration für vorhandene D1-Datenbanken
- `migrations/0003_city_sites.sql`: einmalige Migration für gespeicherte Bauplätze auf der Rom-Karte
- `migrations/0004_wallet_balance.sql`: einmalige Migration des verfügbaren Guthabens
- `wrangler.toml`: Worker-, Assets- und D1-Konfiguration
- `lib/main.dart`: Flutter-Oberfläche und Browser-Einstieg
- `lib/app_state.dart`: Spielzustand und Belohnungslogik
- `lib/game_data.dart`, `lib/verb_builder.dart`: JSON-Kataloge und Verbformen
- `lib/app_services.dart`: lokale Speicherung und Worker-APIs
- `web/`: Flutter-Web-Startseite und App-Metadaten
- `public/data/wheels.json`: Daten des kostenlosen Grundrads
- `public/data/shop.json`: kaufbare Radpakete und Skin-Paletten
- `public/data/nouns.json`: Substantive mit vollständigen Kasus- und Numerusformen

Im Reiter **Städte** kaufen angemeldete Spieler Baumaterial mit Assen und investieren es auf einer interaktiven Karte. Stadtinvestitionen werden direkt vom serverseitig gespeicherten verfügbaren Guthaben abgezogen. Die Haus-Silhouetten füllen sich entsprechend dem Ausbau. 20 Materialien (80 Asse) ergeben ein Haus. Fertige Häuser geben je 1 Gloria; freigeschaltete Wahrzeichen kosten bei Fertigstellung zusätzlich 5 Gloria. Häuser erzeugen je 1 As Steuer pro Stunde, solange die Seite sichtbar geöffnet ist. Die Windows-Desktop-App verbindet sich für Rangliste und Städte mit dem veröffentlichten Backend unter `tempo-tempo.cozmo-city.com`; im Web bleibt die API auf derselben Domain.

Die Stadtreise führt durch **Rom**, **Trier** und **Verona**. Nach Fertigstellung aller fünf Wahrzeichen einer Stadt wird automatisch die nächste freigeschaltet; das letzte Wahrzeichen wird jeweils erst ab 80 Häusern freigeschaltet. Gloria und die steuerfinanzierten Asse sind städteübergreifend, Baufortschritt und Wohnviertel bleiben je Stadt getrennt. Bestehende römische Bauplätze und Gloria bleiben erhalten.

Der Shop bietet drei zusätzliche Verb-Räder und drei kaufbare Skins. Käufe und Ausrüstung werden lokal im Browser gespeichert und sind nicht zwischen Geräten synchronisiert. Bei der Rangliste meldet „Mitmachen“ mit Klassencode und Spitzname am vorhandenen Konto an oder legt ein neues an. Gesamtverdienst und verfügbares Guthaben werden separat synchronisiert; eine erneute Anmeldung lädt das gespeicherte Guthaben. Die Rangliste zeigt zusätzlich den insgesamt investierten Stadtfortschritt in Materialien.

Das Layout passt sich kleinen Bildschirmen an: Die Drehscheibe lässt sich einklappen. Ein automatischer Dunkelmodus folgt der Systemeinstellung; Vollbild und Drucken verwenden die Browserfunktionen.

Die Spielbereiche sind auch direkt verlinkbar: `#practice`, `#identify`, `#my-verbs`, `#shop`, `#rome`, `#leaderboard` und `#help`. Browser-Zurück und -Vorwärts wechseln zwischen den zuletzt geöffneten Bereichen.

Über die Wortart-Auswahl gibt es zwei Übungsarten für Substantive: deutsche Vorgaben ins Lateinische übertragen sowie eine lateinische Form nach Substantiv, Kasus und Numerus bestimmen. Das Substantivrad zeigt die fünf Deklinationsklassen mit ausgewählten Formen aller fünf Deklinationen; der Genitiv Singular und das Genus gehören jeweils zum Lemma. Die Formen sind im Katalog vollständig hinterlegt, damit auch Neutra, i-Stämme und besondere Vokativformen nicht durch pauschale Endungsregeln verfälscht werden.
## Qualitätssicherung

```sh
flutter analyze --fatal-infos
flutter test
node --test test/worker_city_test.mjs test/worker_wallet_test.mjs
flutter build web --no-wasm-dry-run
```

Die lokale Speicherung übernimmt die bestehenden Browser-Schlüssel einschließlich Guthaben, Shop-Besitz, Einstellungen, eigenen Verben, Ranglisten-Konto und Spielstatistik. Rangliste und Städte verwenden weiterhin denselben Worker-Endpunkt und D1-Datensatz; die vorhandenen Rom-Spielstände werden automatisch in das Mehrstädteformat übernommen. Für Android, iOS, Linux, macOS und Windows sind Flutter-Runner vorhanden. Die iOS-Simulator-App ist nicht für die Installation auf echten iPhones geeignet.
