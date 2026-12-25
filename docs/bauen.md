# Selbst bauen

Du brauchst einen Mac mit Xcode und dem SDK von iOS 26 oder neuer.

```bash
git clone https://github.com/YONN2222/zapp-next-ios.git
cd zapp-next-ios
open Zapp.xcodeproj
```

In Xcode das Schema Zapp wählen und starten. Für ein echtes Gerät brauchen die Targets Zapp und ZappWidgets dein eigenes Signing-Team. Lehnt Xcode die Bundle-IDs oder die App-Gruppe ab, trage eigene ein. Der Name der Gruppe steht in `Zapp.entitlements` und in `WidgetData.swift`.

## Tests

In Xcode mit Cmd+U oder im Terminal, mit einem Simulator, den es bei dir gibt:

```bash
xcodebuild -project Zapp.xcodeproj -scheme Zapp -destination "platform=iOS Simulator,name=iPhone 17" test
```

Einige Tests spielen echte Videos der Sender ab. Sie laufen nur mit `TEST_RUNNER_ZAPP_LIVE_TESTS=1` vor `xcodebuild`.

## Downloads ein- oder ausschalten

Die Umgebungsvariable `ZAPP_DOWNLOADS` legt beim Bauen fest, ob Sendungen heruntergeladen werden können.

| Wert | Ergebnis |
| --- | --- |
| nicht gesetzt oder leer | Downloads sind an |
| `true` | Downloads sind an |
| `false` | Alle Download-Knöpfe, Listen und Einstellungen fehlen |
| alles andere | Der Build bricht mit einer Fehlermeldung ab |

Im Terminal:

```bash
ZAPP_DOWNLOADS=false xcodebuild -project Zapp.xcodeproj -scheme Zapp -sdk iphoneos build
```

In Xcode: beim Target Zapp unter Build Settings eine User-Defined Setting `ZAPP_DOWNLOADS` mit dem Wert `true` oder `false` anlegen. Sie hat Vorrang vor der Umgebungsvariable, also nicht committen.

Auf GitHub: unter Settings, Secrets and variables, Actions eine Repository-Variable `ZAPP_DOWNLOADS` anlegen. Der Workflow gibt sie an den Build weiter.

## Nutzungszahlen

Ohne weitere Angaben sammelt ein eigener Build nichts. Für einen eigenen [Umami](https://umami.is)-Server beim Bauen beide Umgebungsvariablen setzen, auf GitHub als Repository-Variablen mit denselben Namen:

- `ZAPP_ANALYTICS_URL`: Adresse des Servers, nur mit `https://`
- `ZAPP_ANALYTICS_ID`: Kennung der Website in Umami

Auch dann sendet die App erst etwas, wenn der Nutzer zugestimmt hat. Was gesendet wird, steht unter [Datenschutz](datenschutz.md).
