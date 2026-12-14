<p align="center">
  <img src="assets/icon/app_icon.png" alt="MediaVore icon" width="96" />
</p>

<h1 align="center">MediaVore</h1>

<p align="center">
  🇬🇧 <strong>English</strong> &nbsp;|&nbsp; 🇫🇷 <a href="README.fr.md">Français</a>
</p>

<p align="center">
  A local-first Flutter app to track the movies, TV series and books you have watched, read, or want to.
</p>

<p align="center">
  <a href="https://github.com/Zimberts/MediaVore/releases/latest">
    <img src="https://img.shields.io/github/v/release/Zimberts/MediaVore" alt="Latest release" />
  </a>
  <a href="https://github.com/Zimberts/MediaVore/actions/workflows/ci.yml">
    <img src="https://github.com/Zimberts/MediaVore/actions/workflows/ci.yml/badge.svg" alt="CI" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/Zimberts/MediaVore" alt="MIT License" />
  </a>
  <img src="https://img.shields.io/badge/platform-Android%20%7C%20iOS%20(source)-blue" alt="Platforms" />
</p>

<p align="center">
  <a href="https://github.com/Zimberts/MediaVore/releases/latest/download/mediavore.apk">
    <strong>Download Android APK (latest)</strong>
  </a>
  &nbsp;·&nbsp;
  <a href="https://github.com/Zimberts/MediaVore/releases">All releases</a>
  &nbsp;·&nbsp;
  <a href="https://zimberts.github.io/MediaVore/">Website</a>
</p>

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="DOCS/screenshots/home.png" alt="Home screen" width="220" /><br />
      <sub><strong>Home</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/discover.png" alt="Discover screen" width="220" /><br />
      <sub><strong>Discover</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/detail.png" alt="Media Details screen" width="220" /><br />
      <sub><strong>Media Details</strong></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="DOCS/screenshots/library.png" alt="Library screen" width="220" /><br />
      <sub><strong>Library</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/together.png" alt="Together screen" width="220" /><br />
      <sub><strong>Together</strong></sub>
    </td>
    <td align="center">
      <img src="DOCS/screenshots/stats.png" alt="Media Stats screen" width="220" /><br />
      <sub><strong>Stats</strong></sub>
    </td>
  </tr>
</table>

## Features

- **Home**: *Tonight* watchlist picks, *In Progress* series (with next-episode suggestions) and books (with page progress), and *Upcoming* movie and episode releases grouped by period.
- **Discover**: Search movies, TV series, people (TMDB) and books (Open Library) with filters (sort, decade, genres, rating, runtime, hide seen), trending titles, personalized *Because you watched* rows, and a swipe mode with its own persistent filters that mixes movies, series and books.
- **Media Details**: Ratings, *Where to Watch* streaming availability (JustWatch via TMDB), clickable cast and person pages, saga/collection tracking, collapsible seasons with episode checklists, rewatch cycles, and editable watch dates/counts (Advanced Mode).
- **Books**: Track books alongside movies and series, with a reading status, page progress and multiple reads. Add a book by searching, by scanning or typing its ISBN (Open Library, then Google Books with your own optional key), or by pasting a link to prefill it. Book pages show screen adaptations (Wikidata) and open the author's works, and a saga can mix a book cycle with its film collection.
- **Manual media**: Add movies, series and videos that TMDB does not know. Pasting a YouTube, Vimeo or Dailymotion link prefills the entry, and several links can form a video series.
- **Library**: Custom lists with sorting, filtering, multi-select, sharing (the list order is kept), and movies of the same saga stacked into one collapsible entry, alongside a daily-grouped watch history.
- **Together**: Find what to watch or read with friends offline — exchange watchlists via QR code, view common titles, and vote pass-the-phone style. Manual media stay on your device.
- **Me, Stats & Achievements**: Watch-time and reading statistics, gamified achievements (including Books achievements) with tiers and hidden badges, 15 theme palettes (light & dark), English & French localization, and full `.mdv` backup & restore (append, replace, merge).
- **First launch & updates**: A guided onboarding (language, tour, TMDB key, backup import), whose introduction can be replayed from Settings. The APK from GitHub Releases checks for new versions, then downloads, verifies and installs them in the app.

For planned features and upcoming milestones, see [GitHub Issues](https://github.com/Zimberts/MediaVore/issues) (including the [`v1.5.0`](https://github.com/Zimberts/MediaVore/labels/v1.5.0) label).

## Installation

### Android

1. Download [`mediavore.apk`](https://github.com/Zimberts/MediaVore/releases/latest/download/mediavore.apk) (and optionally [`mediavore.apk.sha256`](https://github.com/Zimberts/MediaVore/releases/latest/download/mediavore.apk.sha256)).
2. *(Optional)* Verify the download integrity:
   ```sh
   sha256sum -c mediavore.apk.sha256
   ```
   *(Versioned releases also publish `mediavore-vX.Y.Z.apk` and `mediavore-vX.Y.Z.apk.sha256`.)*
3. Allow installing apps from unknown sources if prompted by Android, then open the APK to install.

### iOS

There is no public iOS distribution at this time. Building for iOS requires Xcode and an Apple Developer account; see [DOCS/ios-release.md](DOCS/ios-release.md).

### TMDB API Key

MediaVore fetches movie and series metadata (posters, synopses, release dates, streaming providers) from The Movie Database (TMDB) using your own free personal key.

On first launch, the onboarding screen guides you to [TMDB API Settings](https://www.themoviedb.org/settings/api) to create and paste your v3 API key or v4 Read Access Token. You can also skip this step and configure it later in **Me › Settings › TMDB API Credential**.

### Google Books API Key (optional)

Books are looked up on [Open Library](https://openlibrary.org/), which needs no key. When an ISBN is not found there, MediaVore can also query Google Books with your own free API key, set in **Me › Settings › Google Books API Key**. The key is stored securely on the device.

## Development

### Prerequisites

- Flutter `3.47.6` (pinned in [`.github/workflows/ci.yml`](.github/workflows/ci.yml))
- Dart `^3.10.4` (see [`pubspec.yaml`](pubspec.yaml))

### Setup

```sh
flutter doctor
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
./tool/screenshots.sh                                   # regenerate DOCS/screenshots/*.png offline
```

Install the git hooks once per clone (enforces Conventional Commits and `dart format`):

```sh
pip install pre-commit
pre-commit install
```

### Documentation

- [AGENTS.md](AGENTS.md) — architecture, conventions, and development workflow
- [DOCS/deep-links.md](DOCS/deep-links.md) — Android App Links (`assetlinks.json`) configuration
- [DOCS/i18n.md](DOCS/i18n.md) — localization guide
- [DOCS/export-format.md](DOCS/export-format.md) — `.mdv` backup & import format (ZIP of CSV files)
- [DOCS/releasing.md](DOCS/releasing.md) — release process

## Contributing

Commit messages and pull request titles must follow [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/) (`<type>(<scope>)!: <description>`). See [.ai/rules/commits.md](.ai/rules/commits.md) for the allowed types, scope conventions, and branch naming rules.

When updating documentation, please keep `README.md` and [`README.fr.md`](README.fr.md) in sync.

## Attributions & License

<a href="https://www.themoviedb.org/">
  <img src="https://www.themoviedb.org/assets/2/v4/logos/v2/blue_short-8e7b30f73a4020692ccca9c88bafe5dcb6f8a62a4c6bc55cd9ba82bb2cd95f6c.svg" alt="TMDB" width="120" />
</a>

- This product uses the TMDB API but is not endorsed or certified by TMDB.
- Streaming availability data provided by [JustWatch](https://www.justwatch.com/) via TMDB.
- Licensed under the [MIT License](LICENSE).
