# Agent Guide

Diese Datei ist für Coding Agents gedacht, die das Projekt ohne Vorwissen weiterentwickeln.

## Projektüberblick

`Clipboard Webpage` ist eine bewusst kleine Single-File-PHP-App. Sie dient als privates, PIN-geschütztes Clipboard für Text und temporäre Dateiübertragungen.

Die Laufzeitdaten liegen standardmäßig im Projektverzeichnis:

- `data.json`: Text-Einträge
- `files.json`: Metadaten zu Uploads
- `api-tokens.json`: Hashes und Zugriff (`scopes`) der API-Tokens (liegt neben `data.json`)
- `insights.json`: Meldungen des schwarzen Bretts „Erkenntnisse“ (liegt neben `data.json`)
- `uploads/`: zufällig benannte Datei-Blobs und temporäre Chunk-Ordner

Diese Dateien und Ordnerinhalte sind lokale Laufzeitdaten und dürfen nicht ins Git-Repository.

## Dateistruktur

```text
.
├── index.php              # App, Routing, Auth, Storage, HTML, CSS, JS
├── setup.php              # Einrichtung beim ersten Aufruf (nur über index.php, ohne config.php)
├── config.example.php     # Vorlage für lokale Konfiguration
├── config.php             # lokale Konfiguration, nicht committen
├── .htaccess              # Schutz für JSON-Speicher und config.php
├── uploads/
│   └── .htaccess          # blockiert direkten Zugriff auf Upload-Blobs
├── claude-skill/          # Claude-Code-Skills + bash-Clients (nicht im Release)
│   ├── clipboard/         # Texte und Dateien im Clipboard
│   └── erkenntnisse/      # schwarzes Brett: Anleitung, Vorlage, Client
├── dev/                   # lokale Dev-Umgebung (Router, Dev-Config, Startskript, Smoke-Test)
│   ├── apache.ps1         # Steuerung des lokalen Apache in WSL
│   └── apache/            # vHost, Setup-Skript und PHP-Grenzen wie beim IONOS-Hosting
│   ├── livecheck.sh       # Prüfung einer Live-Instanz von außen (nach jedem Deployment)
│   ├── check-changelog.sh # prüft, ob ein PR einen CHANGELOG-Eintrag unter „Unreleased“ hat
│   ├── build-release.ps1  # Release-ZIP lokal bauen (git archive)
│   └── release.ps1        # Release vorbereiten: CHANGELOG, Commit, Tag
├── .github/workflows/     # CI (ci.yml), CHANGELOG-Prüfung (changelog.yml), Deployment bei Push auf main (deploy.yml), Release beim Tag v* (release.yml)
├── README.md              # Nutzer- und Deployment-Doku
├── SECURITY.md            # Sicherheitsnotizen
├── CHANGELOG.md           # Projektänderungen
└── LICENSE                # MIT
```

## Architektur

- Es gibt keinen Router und keine Framework-Abhängigkeiten.
- `index.php` verarbeitet Login, Logout, Textaktionen, Dateiaktionen, JSON-Polling und HTML-Ausgabe.
- Authentifizierung erfolgt über einen PIN und eine PHP-Session.
- Uploads werden im Browser in 5-MB-Chunks gesendet und serverseitig zusammengesetzt.
- Downloads laufen immer über `index.php?download=...` (bzw. `?api=files&id=...`), damit der PIN- bzw. Token-Schutz greift.
- REST-API: Anfragen mit `?api=...` beantwortet `runApi()` noch vor `session_start()`. Sie authentifizieren sich nur per API-Token (Header `X-Clipboard-Token` oder `Authorization: Bearer`), nie per Session. Oberfläche und API nutzen dieselben Funktionen (`addEntry()`, `deleteEntry()`, `storeUpload()`, `receiveChunk()`, `deleteFile()`, `clearAll()`, `sendFile()`).
- API-Tokens werden in der Oberfläche unter „API-Zugänge“ erzeugt und widerrufen (`createToken()`, `deleteToken()`); gespeichert wird nur der SHA-256-Hash. Jedes Token hat einen Zugriff (`TOKEN_SCOPES`: `clipboard`, `insights`); `runApi()` prüft ihn, Tokens ohne `scopes` dürfen beides.
- Schwarzes Brett „Erkenntnisse“: `?view=insights` in der Oberfläche, `?api=insights` in der API (`runInsightsApi()`). Gespeichert in `insights.json`, gelesen und geschrieben nur über `insightsTx()` (Dateisperre, entfernt abgelaufene Meldungen). Die Phase (hot, aktuell, Archiv) ergibt sich aus dem Alter (`insightPhase()`).
- Direkter Zugriff auf Upload-Dateien soll durch `uploads/.htaccess` verhindert werden.

## Wichtige Invarianten

- Keine neuen Aktionen dürfen vor der Authentifizierungsprüfung erreichbar sein. Einzige Ausnahme ist `setup.php`: nur solange keine `config.php` existiert, nur im 30-Minuten-Zeitfenster und nie direkt aufrufbar. Die REST-API prüft ihr Token als Erstes in `runApi()`; neue API-Aktionen gehören hinter diese Prüfung.
- Konstanten, die die API braucht, oben bei `TOKEN_SCOPES` definieren: `runApi()` läuft vor dem Rest der Datei, und anders als Funktionen werden `const`-Anweisungen erst beim Durchlaufen definiert.
- API-Tokens nie aus der URL lesen und nie im Klartext speichern. Neue API-Aktionen in README (Abschnitt „REST-API“), im Skill (`claude-skill/clipboard/`) und in `dev/smoketest.php` ergänzen.
- `setup.php` enthält Kopien von `.htaccess` und `uploads/.htaccess`. Wer diese Dateien ändert, passt `setupHtaccessFiles()` mit an; `dev/smoketest.php` prüft die Übereinstimmung.
- Jede neue verändernde Aktion muss im CSRF-Block von `index.php` erfasst sein (`$changesState`). POST ist automatisch abgedeckt, GET-Aktionen müssen dort ergänzt werden, und Links/Formulare müssen `csrf` mitsenden.
- Upload-Blobs dürfen nie direkt öffentlich verlinkt oder anhand ihres Dateinamens ausgeliefert werden.
- `config.php`, JSON-Daten und Upload-Inhalte bleiben aus Git ausgeschlossen.
- Das Release-ZIP enthält nur Laufzeitdateien. Neue Dateien, die nicht auf den Webserver gehören, bekommen eine `export-ignore`-Zeile in `.gitattributes`; neue Laufzeitdateien werden in der Liste im CI-Schritt „Inhalt des Release-ZIPs prüfen“ ergänzt.
- Jeder PR, der mehr als Doku ändert, bekommt eine Zeile unter „## Unreleased“ in `CHANGELOG.md`, die beschreibt, was live geht. `.github/workflows/changelog.yml` (Skript `dev/check-changelog.sh`) prüft das; Ausnahme nur per Label `kein-changelog` für Tippfehler oder reine Doku-Korrekturen.
- Jeder Merge auf `main` wird automatisch per SFTP ausgerollt. `main` muss also immer ein deploybarer Stand sein. Das Deployment lädt nur das Release-Paket hoch und löscht nie etwas auf dem Server (`mirror` ohne `--delete`); daran nichts ändern, sonst gehen Laufzeitdaten verloren.
- UI-Texte sind aktuell Deutsch; neue sichtbare Texte bitte ebenfalls Deutsch halten.
- Keine Datenbank oder Build-Toolchain hinzufügen, wenn die Aufgabe nicht ausdrücklich danach verlangt.
- Bei Sicherheitsänderungen immer README und SECURITY prüfen und aktualisieren.

## Typische Änderungsstellen

- Konfiguration: oberer Block in `index.php` und `config.example.php`
- Textspeicher: `loadEntries()`, `saveEntries()` und Textaktionen
- Datei-Metadaten: `loadFiles()`, `saveFiles()` und Dateiaktionen
- Upload-Verhalten: `receiveChunk()` und JavaScript-Konstante `CHUNK_SIZE`
- Schwarzes Brett: `insightsTx()`, `insightInput()`, `runInsightsApi()` und der Block `$view === 'insights'` im HTML
- REST-API: `runApi()` und die Token-Funktionen darüber
- Darstellung: `<style>` und gerendertes HTML in `index.php`
- Client-Interaktion: JavaScript am Ende von `index.php`

## Verifikation

Vor Abschluss einer Änderung mindestens ausführen:

```bash
php -l index.php
```

Für UI- oder Upload-Änderungen zusätzlich den Dev-Server starten (`pwsh -File dev/serve.ps1`) und den Smoke-Test ausführen:

```bash
php dev/smoketest.php
```

Der Dev-Server nutzt `dev/router.php` als Ersatz für `.htaccess` und speichert in `.devdata/` (Test-PIN siehe `dev/config.dev.php`). Wenn du Schutzregeln in `.htaccess` änderst, passe `dev/router.php` und die Prüfungen in `dev/smoketest.php` mit an.

Änderungen an `.htaccess`, Uploads oder PHP-Grenzen zusätzlich gegen den lokalen Apache prüfen, der das Produktiv-Hosting (IONOS, PHP 8.3 als FastCGI) nachbildet:

```bash
pwsh -File dev/apache.ps1 start
php dev/smoketest.php http://localhost:8081
```

Zusätzlich manuell prüfen:

- Login und Logout
- Text speichern, kopieren und löschen
- Datei hochladen, herunterladen und löschen
- `Alle löschen`
- Auto-Refresh im angemeldeten Zustand
- Verhalten bei leerem Clipboard
- Bei Änderungen an `setup.php`: Kopie von `index.php` und `setup.php` in einen leeren Ordner unter dem lokalen Apache legen und das Setup durchspielen (Selbstprüfung muss grün sein)

## Sicherheits-Checkliste für Agents

- Wird `htmlspecialchars()` oder ein anderer sicherer Escaping-Pfad für alle nutzergenerierten Werte genutzt?
- Bleibt `basename()` oder ein gleichwertiger Schutz für sichtbare Upload-Namen erhalten?
- Werden gespeicherte Dateinamen weiterhin zufällig erzeugt?
- Werden Downloads nur nach Authentifizierung und nur per Datei-ID ausgeliefert?
- Wird bei neuen Dateien `.gitignore` angepasst, falls Laufzeitdaten entstehen?
- Werden `.htaccess`-Regeln nicht entfernt, ohne Ersatz in der Doku zu beschreiben?

## Stil

Dieses Projekt bevorzugt einfache, direkt lesbare Änderungen. Wenn eine neue Funktion mit wenigen klaren Funktionen in `index.php` verständlich bleibt, ist das besser als eine frühe Aufteilung in viele Dateien. Größere Features dürfen natürlich modulare Struktur bekommen, sollten dann aber in README und dieser Datei erklärt werden.
