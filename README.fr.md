<p align="center">
  <img src="assets/icon/app_icon.png" alt="Icône MediaVore" width="96" />
</p>

<h1 align="center">MediaVore</h1>

<p align="center">
  🇬🇧 <a href="README.md">English</a> &nbsp;|&nbsp; 🇫🇷 <strong>Français</strong>
</p>

<p align="center">
  Une application Flutter locale pour suivre les films, séries et livres que vous avez vus, lus ou souhaitez découvrir.
</p>

<p align="center">
  <a href="https://github.com/Zimberts/MediaVore/releases/latest">
    <img src="https://img.shields.io/github/v/release/Zimberts/MediaVore" alt="Dernière version" />
  </a>
  <a href="https://github.com/Zimberts/MediaVore/actions/workflows/ci.yml">
    <img src="https://github.com/Zimberts/MediaVore/actions/workflows/ci.yml/badge.svg" alt="CI" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/Zimberts/MediaVore" alt="Licence MIT" />
  </a>
  <img src="https://img.shields.io/badge/platform-Android%20%7C%20iOS%20(source)-blue" alt="Plateformes" />
</p>

<p align="center">
  <a href="https://github.com/Zimberts/MediaVore/releases/latest/download/mediavore.apk">
    <strong>Télécharger l'APK Android (dernière version)</strong>
  </a>
  &nbsp;·&nbsp;
  <a href="https://github.com/Zimberts/MediaVore/releases">Toutes les versions</a>
  &nbsp;·&nbsp;
  <a href="https://zimberts.github.io/MediaVore/">Site web</a>
</p>

---

## Captures d'écran

<table>
  <tr>
    <td align="center">
      <img src="DOCS/screenshots/fr/home.png" alt="Écran Accueil" width="220" /><br />
      <sub><strong>Accueil</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/fr/discover.png" alt="Écran Découvrir" width="220" /><br />
      <sub><strong>Découvrir</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/fr/detail.png" alt="Écran Fiche média" width="220" /><br />
      <sub><strong>Fiche média</strong></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="DOCS/screenshots/fr/library.png" alt="Écran Bibliothèque" width="220" /><br />
      <sub><strong>Bibliothèque</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/fr/together.png" alt="Écran Ensemble" width="220" /><br />
      <sub><strong>Ensemble</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/fr/stats.png" alt="Écran Statistiques" width="220" /><br />
      <sub><strong>Statistiques</strong></sub>
    </td>
  </tr>
</table>

## Fonctionnalités

- **Accueil** : sélections « À regarder ce soir », séries en cours (avec suggestion du prochain épisode) et livres en cours (avec progression en pages), et sorties à venir (films et épisodes) groupées par période.
- **Découvrir** : recherche de films, séries, personnes (TMDB) et livres (Open Library) avec filtres (tri, décennie, genres, note, durée, masquer les vus), tendances, rangées personnalisées « Parce que vous avez vu » et mode swipe avec ses propres filtres persistants, qui mélange films, séries et livres.
- **Fiche média** : notes, plateformes de streaming « Où regarder » (JustWatch via TMDB), distribution cliquable et fiches de personnes, suivi des sagas/collections, saisons dépliables avec cases à cocher par épisode, cycles de revisionnage et édition des dates/nombre de vues (Mode avancé).
- **Livres** : suivez vos livres avec vos films et séries : statut de lecture, progression en pages et lectures multiples. Ajoutez un livre par recherche, en scannant ou en saisissant son ISBN (Open Library, puis Google Books avec votre clé facultative), ou en collant un lien pour préremplir la fiche. La fiche d'un livre affiche ses adaptations à l'écran (Wikidata) et ouvre les œuvres de l'auteur, et une saga peut mêler un cycle de livres et sa collection de films.
- **Médias manuels** : ajoutez des films, séries et vidéos absents de TMDB. Coller un lien YouTube, Vimeo ou Dailymotion préremplit la fiche, et plusieurs liens peuvent former une série de vidéos.
- **Bibliothèque** : listes personnalisées avec tri, filtres, sélection multiple, partage (l'ordre de la liste est conservé) et films d'une même saga regroupés en une entrée dépliable, ainsi qu'un historique de visionnage groupé par jour.
- **Ensemble** : choisissez quoi regarder ou lire à plusieurs hors ligne — échangez vos listes par QR code, affichez les titres en commun et votez en vous passant le téléphone. Les médias manuels restent sur votre appareil.
- **Moi, Stats & Succès** : statistiques de visionnage et de lecture, succès à débloquer (dont des succès Livres) avec paliers et badges cachés, 15 palettes de thème (clair et sombre), interface en français et en anglais, et sauvegarde/restauration complète au format `.mdv` (ajout, remplacement, fusion).
- **Premier lancement & mises à jour** : un parcours d'accueil guidé (langue, visite, clé TMDB, import d'une sauvegarde), dont l'introduction peut être revue depuis les Paramètres. L'APK des GitHub Releases vérifie les nouvelles versions, puis les télécharge, vérifie et installe depuis l'application.

Pour les fonctionnalités prévues et les prochaines étapes, consultez les [issues GitHub](https://github.com/Zimberts/MediaVore/issues) (notamment le label [`v1.5.0`](https://github.com/Zimberts/MediaVore/labels/v1.5.0)).

## Installation

### Android

1. Téléchargez [`mediavore.apk`](https://github.com/Zimberts/MediaVore/releases/latest/download/mediavore.apk) (et éventuellement [`mediavore.apk.sha256`](https://github.com/Zimberts/MediaVore/releases/latest/download/mediavore.apk.sha256)).
2. *(Optionnel)* Vérifiez l'intégrité du fichier :
   ```sh
   sha256sum -c mediavore.apk.sha256
   ```
   *(Chaque version publiée fournit aussi `mediavore-vX.Y.Z.apk` et `mediavore-vX.Y.Z.apk.sha256`.)*
3. Autorisez l'installation depuis des sources inconnues si Android le demande, puis ouvrez l'APK pour l'installer.

### iOS

Il n'y a pas de distribution publique sur iOS pour le moment. Compiler pour iOS nécessite Xcode et un compte Apple Developer ; voir [DOCS/ios-release.md](DOCS/ios-release.md).

### Clé API TMDB

MediaVore récupère les métadonnées des films et séries (affiches, synopsis, dates de sortie, plateformes de streaming) depuis The Movie Database (TMDB) avec votre clé personnelle gratuite.

Au premier lancement, l'écran d'accueil vous guide vers les [paramètres API TMDB](https://www.themoviedb.org/settings/api) pour créer et coller votre clé API v3 ou votre jeton d'accès en lecture v4. Vous pouvez aussi passer cette étape et la configurer plus tard dans **Moi › Paramètres › Identifiant API TMDB**.

### Clé API Google Books (facultative)

Les livres sont recherchés sur [Open Library](https://openlibrary.org/), sans clé. Quand un ISBN n'y est pas trouvé, MediaVore peut aussi interroger Google Books avec votre propre clé API gratuite, à saisir dans **Moi › Paramètres › Identifiant d'API Google Books**. La clé est stockée de façon sécurisée sur l'appareil.

## Développement

### Prérequis

- Flutter `3.47.6` (version fixée dans [`.github/workflows/ci.yml`](.github/workflows/ci.yml))
- Dart `^3.10.4` (voir [`pubspec.yaml`](pubspec.yaml))

### Installation

```sh
flutter doctor
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
./tool/screenshots.sh -l fr -o DOCS/screenshots/fr       # régénère DOCS/screenshots/fr/*.png hors ligne
```

Installez les hooks git une fois par clone (vérifient Conventional Commits et `dart format`) :

```sh
pip install pre-commit
pre-commit install
```

### Documentation

- [AGENTS.md](AGENTS.md) — architecture, conventions et workflow
- [DOCS/deep-links.md](DOCS/deep-links.md) — configuration des Android App Links (`assetlinks.json`)
- [DOCS/i18n.md](DOCS/i18n.md) — guide d'internationalisation
- [DOCS/export-format.md](DOCS/export-format.md) — format de sauvegarde et d'import `.mdv` (archive ZIP de fichiers CSV)
- [DOCS/releasing.md](DOCS/releasing.md) — processus de release

## Contribuer

Les messages de commit et les titres de pull requests doivent respecter [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/) (`<type>(<scope>)!: <description>`). Consultez [.ai/rules/commits.md](.ai/rules/commits.md) pour la liste des types autorisés, les scopes et le nommage des branches.

Lors de toute mise à jour de la documentation, gardez `README.fr.md` et [`README.md`](README.md) synchronisés.

## Mentions & Licence

<a href="https://www.themoviedb.org/">
  <img src="https://www.themoviedb.org/assets/2/v4/logos/v2/blue_short-8e7b30f73a4020692ccca9c88bafe5dcb6f8a62a4c6bc55cd9ba82bb2cd95f6c.svg" alt="TMDB" width="120" />
</a>

- Ce produit utilise l'API TMDB mais n'est ni approuvé ni certifié par TMDB.
- Données de disponibilité streaming fournies par [JustWatch](https://www.justwatch.com/) via TMDB.
- Distribué sous [licence MIT](LICENSE).
