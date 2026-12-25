<h1 align="center">
  <img src="docs/images/header.jpg" width="760" alt="Zapp Next" />
</h1>

<p align="center">
  ARD, ZDF, ARTE und mehr in einer App.<br /><b>Kostenlos, ohne Werbung, ohne Konto.</b><br />Ein Fork von <a href="https://github.com/mediathekview/zapp">Zapp</a> aus dem MediathekView-Projekt.
</p>

<p align="center">
  <a href="https://github.com/YONN2222/zapp-next-ios/releases/latest"><b>Herunterladen</b></a>
  &nbsp;|&nbsp;
  <a href="#installieren">Installieren</a>
  &nbsp;|&nbsp;
  <a href="https://github.com/YONN2222/zapp-next-android">Zapp Next für Android</a>
  &nbsp;|&nbsp;
  <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="docs/screenshots/de/01.jpg" width="19%" alt="Startseite" /> <img src="docs/screenshots/de/02.jpg" width="19%" alt="Live" /> <img src="docs/screenshots/de/03.jpg" width="19%" alt="Suche" /> <img src="docs/screenshots/de/04.jpg" width="19%" alt="Serie" /> <img src="docs/screenshots/de/05.jpg" width="19%" alt="Downloads" />
</p>

## Was die App kann

Für iPhone und iPad ab iOS 18.6.

<table>
  <tr><td><b>Startseite</b></td><td>Serien, Filme und Dokus aller Mediatheken. Gleiche Reihen und Serien sind zusammengelegt</td></tr>
  <tr><td><b>Live</b></td><td>Programm, Favoriten und regionale Sender</td></tr>
  <tr><td><b>Suche</b></td><td>Über alle Mediatheken, mit Filtern und eigenen Reihen</td></tr>
  <tr><td><b>Player</b></td><td>Sprachen, Untertitel, Schlummerfunktion, Bild-in-Bild und AirPlay</td></tr>
  <tr><td><b>Downloads</b></td><td>Anschauen ohne Internet</td></tr>
  <tr><td><b>Meine Liste</b></td><td>Weiterschauen, Sammlungen, Verlauf und dein Zapp-Jahr</td></tr>
  <tr><td><b>Profile</b></td><td>Für jeden eins, für Kinder mit Altersgrenze und PIN</td></tr>
  <tr><td><b>Abgleich</b></td><td>Auf allen Geräten derselbe Stand, über deine eigene Nextcloud</td></tr>
  <tr><td><b>Klassischer Modus</b></td><td>Wie im alten Zapp: die ganze Mediathek als eine Liste</td></tr>
</table>

Startseite, Sender, Suche und Darstellung passt du an, wie du willst.

<p align="center">
  <img src="docs/screenshots/de/06.jpg" width="49%" alt="Player" /> <img src="docs/screenshots/de/07.jpg" width="49%" alt="Sprache und Untertitel" />
</p>

## Installieren

Zapp Next ist nicht im App Store. Du installierst die App selbst mit deinem kostenlosen Apple-Account. Dafür brauchst du einmal einen Computer mit Kabel.

1. Mit [iloader](https://github.com/nab138/iloader/releases) auf dem Computer **SideStore** auf das iPhone bringen.
2. In SideStore den Tab „Sources“ öffnen, auf das Plus tippen und diese Quelle hinzufügen:
   ```
   https://raw.githubusercontent.com/YONN2222/zapp-next-ios/main/sideload/source.json
   ```
3. Zapp Next in der Quelle antippen und installieren.

**Was ist eine Quelle?** Eine Liste, in der SideStore nachschaut, welche Version die neueste ist. Neue Versionen erscheinen dort von selbst, du musst keine Dateien mehr laden. Die Quelle funktioniert auch in AltStore und LiveContainer.

**Lieber ohne Quelle?** Die Datei `Zapp-<Version>.ipa` von der [Release-Seite](https://github.com/YONN2222/zapp-next-ios/releases/latest) laden und in SideStore unter „My Apps“ über das Plus öffnen.

**Alle 7 Tage** muss SideStore die App erneuern. Das geht am iPhone, ohne Computer.

**Platz schon voll?** Kostenlos erlaubt Apple nur drei solche Apps, SideStore zählt mit. Zapp Next läuft deshalb auch in [LiveContainer](https://livecontainer.github.io/docs/installation/lc_sidestore), dort aber ohne Widgets.

Jeder Schritt im Einzelnen und andere Wege stehen in der [ausführlichen Anleitung](docs/installieren.md).

> Außerhalb Deutschlands blockieren manche Sender einzelne Sendungen oder ihren Live-Stream.

## Mehr

- [Alle Funktionen](docs/funktionen.md)
- [Änderungen](CHANGELOG.md)
- [Datenschutz](docs/datenschutz.md)
- [Selbst bauen](docs/bauen.md)
- [Eigene Releases](docs/releases.md)

## Mitwirkende und Lizenz

Zapp Next ist ein unabhängiger Fork von [Zapp](https://github.com/mediathekview/zapp) und keine App der Sender. Das Original stammt von Christine Coenen und den [Mitwirkenden von MediathekView](https://github.com/mediathekview/zapp/graphs/contributors) und steht unter der [MIT-Lizenz](https://github.com/mediathekview/zapp/blob/main/LICENSE). Der klassische Modus nutzt [MediathekViewWeb](https://mediathekviewweb.de).

Zapp Next für iOS steht unter der [GNU General Public License v3.0](LICENSE).
