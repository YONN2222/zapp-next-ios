# Installieren

[English](#install)

Zapp Next ist nicht im App Store. Du installierst die App selbst und signierst sie mit deinem Apple-Account.

Die Schritte folgen den Anleitungen der genannten Werkzeuge (gelesen am 25. Dezember 2026). **Auf einem echten iPhone mit iOS 27 wurden Installieren und Starten in LiveContainer ausprobiert, alles andere ist noch ungetestet.**

## 1. Empfohlen: SideStore mit der Quelle

So ist Zapp Next eine eigene App auf dem Home-Bildschirm, mit Widgets. Du brauchst einmal einen Computer mit Kabel, dazu WLAN, einen Code auf dem iPhone und einen Apple-Account. Unter Windows zusätzlich iTunes für die Gerätetreiber.

### SideStore auf das iPhone bringen

1. [iloader](https://github.com/nab138/iloader/releases) auf dem Computer installieren. Offizielle Quellen sind nur dieses GitHub-Projekt und [iloader.app](https://iloader.app).
2. iPhone anschließen und „Diesem Computer vertrauen“ bestätigen.
3. In iloader mit dem Apple-Account anmelden, das Gerät wählen und **SideStore (Stable)** installieren.
4. Auf dem iPhone unter Einstellungen, Allgemein, VPN & Geräteverwaltung deinem Account vertrauen.
5. Unter Einstellungen, Datenschutz & Sicherheit ganz unten den Entwicklermodus einschalten. Das iPhone startet neu.
6. LocalDevVPN installieren und verbinden. SideStore braucht es bei jedem Installieren, Aktualisieren und Erneuern. Im App Store gibt es LocalDevVPN für neue Nutzer nicht mehr. Wer es schon hatte, findet es dort unter den gekauften Apps, alle anderen bekommen es in der EU über AltStore PAL, siehe Voraussetzungen unten.
7. SideStore öffnen und mit demselben Apple-Account anmelden.
8. Unter „My Apps“ neben SideStore auf „7 DAYS“ tippen. Fragt SideStore nach einem neuen Zertifikat, zustimmen.

Anleitung von SideStore: [Voraussetzungen](https://docs.sidestore.io/docs/installation/prerequisites) und [Installation](https://docs.sidestore.io/docs/installation/install).

### Zapp Next installieren

1. In SideStore den Tab „Sources“ öffnen, auf das Plus tippen und diese Quelle hinzufügen:
   ```
   https://raw.githubusercontent.com/YONN2222/zapp-next-ios/main/sideload/source.json
   ```
2. Zapp Next in der Quelle antippen und installieren.
3. Fragt SideStore nach den App-Erweiterungen, behalte sie. Ohne sie fehlen die Widgets.

**Was ist eine Quelle?** Eine Liste, in der steht, welche Version die neueste ist und wo sie liegt ([SideStore: App Sources](https://docs.sidestore.io/docs/advanced/app-sources)).

**Wie kommen Updates?** Nach jedem Release steht die neue Version in der Quelle. SideStore bietet sie dann an, mit LocalDevVPN verbunden tippst du auf Aktualisieren. Deine Daten bleiben erhalten.

**Alle 7 Tage** muss die App erneuert werden, sonst startet sie nicht mehr. SideStore versucht es im Hintergrund. Von Hand geht es mit LocalDevVPN unter „My Apps“.

## 2. IPA von Hand

Ohne Quelle suchst du selbst nach neuen Versionen.

1. SideStore wie oben auf das iPhone bringen.
2. Die Datei `Zapp-<Version>.ipa` von der [Release-Seite](https://github.com/YONN2222/zapp-next-ios/releases/latest) auf das iPhone laden. Daneben liegt ihre SHA-256-Prüfsumme.
3. LocalDevVPN verbinden, in SideStore unter „My Apps“ auf das Plus tippen und die Datei wählen.

Die Datei ist nicht signiert, das übernimmt dein Werkzeug. Für ein Update lädst du die neue Datei und installierst sie genauso über die vorhandene App.

## 3. LiveContainer, wenn der Platz nicht reicht

Mit einem kostenlosen Apple-Account sind nur drei solche Apps gleichzeitig erlaubt, SideStore zählt mit. LiveContainer führt andere Apps in sich aus. So viele Apps du darin auch hast, für Apple ist es eine einzige. **Widgets gibt es dort nicht.**

1. iloader installieren und das iPhone verbinden wie [oben](#sidestore-auf-das-iphone-bringen).
2. In iloader anmelden, das Gerät wählen und **LiveContainer + SideStore** installieren, die Variante Nightly. LiveContainer nennt seine letzte stabile Version veraltet. SideStore ist darin schon enthalten.
3. Deinem Account vertrauen, den Entwicklermodus einschalten und LocalDevVPN verbinden, alles wie oben.
4. In LiveContainer oben links das eingebaute SideStore öffnen, dort mit demselben Account anmelden und unter „My Apps“ auf „Refresh All“ tippen.
5. SideStore schließen, LiveContainer öffnen und in den Einstellungen „Import Certificate from SideStore“ antippen.
6. Die [Quelle](#zapp-next-installieren) in LiveContainer hinzufügen und Zapp Next dort installieren. Oder die IPA laden, in LiveContainer auf das Plus tippen und die Datei wählen.
7. Wer ein eigenes Symbol auf dem Home-Bildschirm will, hält Zapp Next in LiveContainer gedrückt und folgt [Add to Home Screen](https://livecontainer.github.io/docs/guides/add-to-home-screen).
8. **Alle 7 Tage** LocalDevVPN verbinden und im eingebauten SideStore erneuern.

Anleitung von LiveContainer: [LiveContainer + SideStore](https://livecontainer.github.io/docs/installation/lc_sidestore).

Gut zu wissen:

- Apps in LiveContainer sind nicht voneinander getrennt, eine kann die Daten einer anderen lesen. Installiere dort nur, was du kennst.
- Widgets und andere App-Erweiterungen sowie Push-Nachrichten aus dem Netz gehen nicht.
- Kommen keine Erinnerungen oder reagiert die Dateiauswahl nicht: Zapp Next in LiveContainer gedrückt halten und in den App-Einstellungen „Fix Local Notifications“ oder „Fix File Picker“ einschalten.
- Sieht die Leiste unten alt aus statt nach Glas: ebenfalls dort „Spoof SDK Version“ einschalten.
- Dort noch ungetestet: Abspielen, Bild-in-Bild, Ton im Hintergrund, AirPlay, Downloads, Erinnerungen, Sicherung laden und das App-Symbol.

## 4. Andere Wege

- **AltStore:** [installieren](https://altstore.io) ([Anleitung für Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)), dann die Quelle hinzufügen oder unter „My Apps“ über das Plus die IPA wählen. Zum Erneuern muss AltServer auf deinem Computer erreichbar sein.
- **Sideloadly:** [Sideloadly](https://sideloadly.io) am Computer starten, IPA hineinziehen und mit dem Apple-Account anmelden. Unter Windows brauchst du dafür iTunes und iCloud von der Apple-Website, nicht aus dem Microsoft Store.
- **Xcode:** auf einem Mac [selbst bauen](bauen.md).

## 5. Gut zu wissen

- **iOS 18.6 oder neuer.**
- **Kostenloser Apple-Account:** höchstens 3 so installierte Apps je Gerät und 10 App-IDs in 7 Tagen. Zapp Next braucht mit seinen Widgets zwei davon ([Apple](https://developer.apple.com/support/compare-memberships/)). Mit dem bezahlten Entwicklerprogramm hält die Signatur ein Jahr.
- **Du hattest schon das alte Zapp aus diesem Projekt?** Installiere mit demselben Apple-Account und demselben Werkzeug darüber. Lesezeichen, Fortschritt, Downloads, Suchverlauf und deine Senderliste werden übernommen.
- **Updates:** Lösche die App nicht vorher, sonst sind deine Daten weg. Sicher ist sicher: in den Einstellungen „Sicherung speichern“.

## 6. Kurze Fragen

**Warum nicht im App Store?** Zapp Next wird nur als Quellcode und IPA auf GitHub verteilt.

**Kostet es etwas?** Nein. Ein kostenloser Apple-Account reicht.

**Was passiert mit meinen Daten?** Verlauf, Profile und Listen bleiben auf dem Gerät, außer du richtest den Abgleich über deine eigene Cloud ein. Mehr unter [Datenschutz](datenschutz.md). Deinen Apple-Account gibst du dem Werkzeug, mit dem du installierst, nicht Zapp Next.

# Install

Zapp Next is not in the App Store. You install it yourself and sign it with your Apple Account.

The steps follow the guides of the tools (read on 25 December 2026). **On a real iPhone with iOS 27, installing and starting inside LiveContainer was tried. Everything else is still untested.**

## 1. Recommended: SideStore with the source

This way Zapp Next is an app of its own on the home screen, with widgets. You need a computer with a cable once, and Wi-Fi, a passcode on the iPhone and an Apple Account. On Windows also iTunes for the device drivers.

### Put SideStore on the iPhone

1. Install [iloader](https://github.com/nab138/iloader/releases) on the computer. Its only official sources are this GitHub project and [iloader.app](https://iloader.app).
2. Connect the iPhone and confirm "Trust This Computer".
3. Sign in to iloader with the Apple Account, pick your device and install **SideStore (Stable)**.
4. On the iPhone, trust your account under Settings, General, VPN & Device Management.
5. Switch on Developer Mode at the bottom of Settings, Privacy & Security. The iPhone restarts.
6. Install LocalDevVPN and connect. SideStore needs it whenever it installs, updates or refreshes an app. LocalDevVPN is no longer in the App Store for new users. If you had it before, you find it there under your purchased apps, everybody else in the EU gets it through AltStore PAL, see the prerequisites below.
7. Open SideStore and sign in with the same Apple Account.
8. Under "My Apps", tap "7 DAYS" beside SideStore. If SideStore asks for a new certificate, agree.

Guide of SideStore: [prerequisites](https://docs.sidestore.io/docs/installation/prerequisites) and [installation](https://docs.sidestore.io/docs/installation/install).

### Install Zapp Next

1. In SideStore, open the "Sources" tab, tap the plus and add this source:
   ```
   https://raw.githubusercontent.com/YONN2222/zapp-next-ios/main/sideload/source.json
   ```
2. Tap Zapp Next in the source and install it.
3. If SideStore asks about app extensions, keep them. Without them there are no widgets.

**What is a source?** A list that says which version is the latest and where it is ([SideStore: App Sources](https://docs.sidestore.io/docs/advanced/app-sources)).

**How do updates arrive?** After every release the new version is in the source. SideStore then offers it, and with LocalDevVPN connected you tap update. Your data stays.

**Every 7 days** the app has to be refreshed, otherwise it does not start any more. SideStore tries that in the background. By hand it works with LocalDevVPN under "My Apps".

## 2. The IPA by hand

Without the source you look for new versions yourself.

1. Put SideStore on the iPhone as above.
2. Download `Zapp-<version>.ipa` from the [release page](https://github.com/YONN2222/zapp-next-ios/releases/latest) to the iPhone. Its SHA-256 checksum is beside it.
3. Connect LocalDevVPN, tap the plus under "My Apps" in SideStore and pick the file.

The file is not signed, your tool does that. For an update, download the new file and install it over the existing app in the same way.

## 3. LiveContainer, if there is no room left

A free Apple Account allows only three such apps at a time, and SideStore is one of them. LiveContainer runs other apps inside itself. However many you have in it, Apple counts one app. **There are no widgets.**

1. Install iloader and connect the iPhone as [above](#put-sidestore-on-the-iphone).
2. Sign in to iloader, pick your device and install **LiveContainer + SideStore**, the nightly variant. LiveContainer calls its last stable version outdated. SideStore is already part of it.
3. Trust your account, switch on Developer Mode and connect LocalDevVPN, all as above.
4. In LiveContainer, open the built-in SideStore at the top left, sign in there with the same account and tap "Refresh All" under "My Apps".
5. Close SideStore, open LiveContainer and tap "Import Certificate from SideStore" in its settings.
6. Add the [source](#install-zapp-next) in LiveContainer and install Zapp Next there. Or download the IPA, tap the plus in LiveContainer and pick the file.
7. For an icon of its own on the home screen, hold Zapp Next in LiveContainer and follow [Add to Home Screen](https://livecontainer.github.io/docs/guides/add-to-home-screen).
8. **Every 7 days** connect LocalDevVPN and refresh in the built-in SideStore.

Guide of LiveContainer: [LiveContainer + SideStore](https://livecontainer.github.io/docs/installation/lc_sidestore).

Good to know:

- Apps inside LiveContainer are not separated, one can read the data of another. Only install what you know.
- There are no widgets or other app extensions, and no remote push.
- No reminders, or a file dialog that does not react: hold Zapp Next in LiveContainer and switch on "Fix Local Notifications" or "Fix File Picker" in its app settings.
- If the bar at the bottom looks old instead of like glass, switch on "Spoof SDK Version" there.
- Not tested there yet: playing, picture in picture, sound in the background, AirPlay, downloads, reminders, loading a backup and the app icon.

## 4. Other ways

- **AltStore:** [install it](https://altstore.io) ([guide for Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)), then add the source, or tap the plus under "My Apps" and pick the IPA. To refresh, AltServer on your computer has to be reachable.
- **Sideloadly:** start [Sideloadly](https://sideloadly.io) on the computer, drop in the IPA and sign in with your Apple Account. On Windows it needs iTunes and iCloud from the website of Apple, not from the Microsoft Store.
- **Xcode:** [build it yourself](bauen.md) on a Mac.

## 5. Good to know

- **iOS 18.6 or later.**
- **Free Apple Account:** at most 3 such apps per device and 10 App IDs in 7 days. Zapp Next needs two of them because of its widgets ([Apple](https://developer.apple.com/support/compare-memberships/)). With the paid developer program the signature lasts a year.
- **You already had the old Zapp of this project?** Install over it with the same Apple Account and the same tool. Bookmarks, progress, downloads, search history and your list of channels are taken over.
- **Updates:** do not delete the app first, otherwise your data is gone. To be safe, save a backup in the settings.

## 6. Short questions

**Why not in the App Store?** Zapp Next is only given out as source code and as an IPA on GitHub.

**Does it cost anything?** No. A free Apple Account is enough.

**What about my data?** History, profiles and lists stay on the device, unless you set up the sync with your own cloud. More under [privacy](datenschutz.md#privacy). You give your Apple Account to the tool you install with, not to Zapp Next.
