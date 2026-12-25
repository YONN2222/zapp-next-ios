# Eigene Releases

Die Workflows brauchen keine Secrets und laufen auch in einem Fork.

1. Im Xcode-Projekt die Version (`MARKETING_VERSION`) und die Build-Nummer (`CURRENT_PROJECT_VERSION`) setzen: 1 bei einer neuen Version, sonst eins höher. Beides für Zapp und ZappWidgets, und in [CHANGELOG.md](../CHANGELOG.md) einen Abschnitt `## <Version>` schreiben.
2. Auf `main` das Tag `v<Version>` setzen und pushen. [`release.yml`](../.github/workflows/release.yml) testet, baut die unsignierte IPA und legt einen Entwurf auf der Release-Seite an.
3. Den Entwurf von Hand veröffentlichen. Danach trägt der Workflow die Version in [`sideload/source.json`](../sideload/source.json) ein und committet sie auf `main`. Vorabversionen kommen nicht in die Quelle.

Ein Fork hat seine eigene Quelle unter `https://raw.githubusercontent.com/<Name>/<Repository>/main/sideload/source.json`, ab seinem ersten Release.
