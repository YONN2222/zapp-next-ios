<h1 align="center">
  <img src="docs/images/header-en.jpg" width="760" alt="Zapp Next" />
</h1>

<p align="center">
  ARD, ZDF, ARTE and more in one app.<br /><b>Free, no ads, no account.</b><br />A fork of <a href="https://github.com/mediathekview/zapp">Zapp</a> from the MediathekView project.
</p>

<p align="center">
  <a href="https://github.com/YONN2222/zapp-next-ios/releases/latest"><b>Download</b></a>
  &nbsp;|&nbsp;
  <a href="#install">Install</a>
  &nbsp;|&nbsp;
  <a href="https://github.com/YONN2222/zapp-next-android">Zapp Next for Android</a>
  &nbsp;|&nbsp;
  <a href="README.md">Deutsch</a>
</p>

<p align="center">
  <img src="docs/screenshots/en/01.jpg" width="19%" alt="Home" /> <img src="docs/screenshots/en/02.jpg" width="19%" alt="Live" /> <img src="docs/screenshots/en/03.jpg" width="19%" alt="Search" /> <img src="docs/screenshots/en/04.jpg" width="19%" alt="Series" /> <img src="docs/screenshots/en/05.jpg" width="19%" alt="Downloads" />
</p>

## What it does

For iPhone and iPad with iOS 18.6 or later.

<table>
  <tr><td><b>Home</b></td><td>Series, films and documentaries of all broadcasters. Equal rows and series are joined</td></tr>
  <tr><td><b>Live</b></td><td>Programme, favourites and regional channels</td></tr>
  <tr><td><b>Search</b></td><td>Across all broadcasters, with filters and rows of your own</td></tr>
  <tr><td><b>Player</b></td><td>Languages, subtitles, sleep timer, picture in picture and AirPlay</td></tr>
  <tr><td><b>Downloads</b></td><td>Watch without internet</td></tr>
  <tr><td><b>My list</b></td><td>Continue watching, collections, history and your Zapp year</td></tr>
  <tr><td><b>Profiles</b></td><td>One for everybody, for kids with an age limit and a PIN</td></tr>
  <tr><td><b>Sync</b></td><td>The same state on all devices, over your own Nextcloud</td></tr>
  <tr><td><b>Classic mode</b></td><td>Like in the old Zapp: the whole library as one list</td></tr>
</table>

Home, channels, search and appearance can be arranged the way you like.

<p align="center">
  <img src="docs/screenshots/en/06.jpg" width="49%" alt="Player" /> <img src="docs/screenshots/en/07.jpg" width="49%" alt="Language and subtitles" />
</p>

## Install

Zapp Next is not in the App Store. You install it yourself with your free Apple Account. You need a computer with a cable for it once.

1. Put **SideStore** on the iPhone with [iloader](https://github.com/nab138/iloader/releases) on the computer.
2. In SideStore, open the "Sources" tab, tap the plus and add this source:
   ```
   https://raw.githubusercontent.com/YONN2222/zapp-next-ios/main/sideload/source.json
   ```
3. Tap Zapp Next in the source and install it.

**What is a source?** A list in which SideStore looks up the latest version. New versions show up there by themselves, so you do not have to download files any more. The source works in AltStore and LiveContainer too.

**Without a source?** Download `Zapp-<version>.ipa` from the [release page](https://github.com/YONN2222/zapp-next-ios/releases/latest) and open it in SideStore with the plus under "My Apps".

**Every 7 days** SideStore has to refresh the app. That works on the iPhone, without a computer.

**No room left?** Apple allows only three such apps for free, and SideStore is one of them. That is why Zapp Next also runs inside [LiveContainer](https://livecontainer.github.io/docs/installation/lc_sidestore), but without widgets.

Every single step and other ways are in the [full guide](docs/installieren.md#install).

> Outside Germany some broadcasters block single shows or their live stream.

## More

- [Changes](CHANGELOG.md)
- [Privacy](docs/datenschutz.md#privacy)

## Credits and licence

Zapp Next is an independent fork of [Zapp](https://github.com/mediathekview/zapp) and not an app of the broadcasters. The original was made by Christine Coenen and the [contributors of MediathekView](https://github.com/mediathekview/zapp/graphs/contributors) and is released under the [MIT licence](https://github.com/mediathekview/zapp/blob/main/LICENSE). The classic mode uses [MediathekViewWeb](https://mediathekviewweb.de).

Zapp Next for iOS is released under the [GNU General Public License v3.0](LICENSE).
