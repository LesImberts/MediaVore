# Export format (MediaVore)

## Overview

MediaVore exports and imports all user data as a single file with the `.mdv`
extension. The file body is a ZIP archive containing one `.csv` file per data
category:

- `meta.csv` — archive metadata (version, export time, source).
- `seen.csv` — seen/viewing history.
- `likes.csv` — liked items.
- `notifications.csv` — notification subscriptions.
- `quickadd.csv` — quick-add entries (next unseen episodes).
- `lists.csv` — user lists (watchlist and named lists).
- `optouts.csv` — series streaks excluded from quick add.
- `rewatch.csv` — series in an active rewatch cycle.
- `manualmedia.csv` — manually added media items (negative local IDs).
- `books.csv` — books of the library and their reading state.
- `book_reads.csv` — finished reads of those books (re-reads included).

> The `.mdv` extension is the app's own naming for this archive. The import
> dialog also accepts `.zip` files with identical contents as a convenience.

## Archive structure

```
export.mdv
├── meta.csv
├── seen.csv
├── likes.csv
├── notifications.csv
├── quickadd.csv
├── lists.csv
├── optouts.csv
├── rewatch.csv
├── manualmedia.csv
├── books.csv
└── book_reads.csv
```

## CSV files rules

- All text is encoded in UTF-8.
- The first row in every CSV file is a header row identifying the columns.
- List fields (e.g. genres) are formatted as pipe-separated strings within their
  CSV cell (`Action|Drama`).
- Nullable fields are left empty.
- A data file is only present when that category is non-empty. An empty category
  produces no CSV entry in the archive.
- Unknown extra columns are ignored on import. Missing optional columns are
  handled gracefully.
- Dates are ISO8601 strings written in UTC with a `Z` suffix
  (`2025-06-01T21:30:00.000Z`), so an archive denotes the same instants whatever
  the time zone of the exporting and importing devices. Dates without an offset
  (archives written before this rule) are read as local time of the importing
  device.
- Booleans are the strings `true` / `false`.
- Free-text cells (`title`, `listName`, `posterPath`, `genres`, `source`, and
  every text cell of `books.csv` and `book_reads.csv`) whose
  first character after any leading `'` is `=`, `+`, `-`, `@`, tab or CR are
  prefixed with one extra `'` to prevent formula injection when the file is
  opened in a spreadsheet. The importer removes exactly that prefix.

### `meta.csv`

Columns: `version`, `exportedAt`, `source`

- `version` — integer, increment when breaking changes occur. The current
  version is `1`. An archive with a higher (or non-integer) version is rejected;
  an archive without `meta.csv` is read as version `1`.
- `exportedAt` — ISO8601 timestamp of the export.
- `source` — string, optional origin.

### `seen.csv`

Columns: `tmdbId`, `type`, `title`, `posterPath`, `seenDate`, `seasonNumber`, `episodeNumber`, `runtime`, `genres`

- `tmdbId` — int (TMDB id, or negative local id for manual media).
- `type` — `movie` | `tv`.
- `title` — string.
- `posterPath` — nullable string.
- `seenDate` — ISO8601 string.
- `seasonNumber`, `episodeNumber` — nullable int (empty for movies).
- `runtime` — nullable int, minutes.
- `genres` — nullable pipe-separated list of strings.

### `likes.csv`

Columns: `tmdbId`, `type`, `title`

- `tmdbId` — int.
- `type` — `movie` | `tv`.
- `title` — string.

### `notifications.csv`

Columns: `tmdbId`, `type`, `title`, `posterPath`, `releaseDate`, `seasonNumber`, `episodeNumber`, `autoNotify`

- `tmdbId` — int.
- `type` — `movie` | `tv`.
- `title` — string.
- `posterPath` — nullable string.
- `releaseDate` — nullable ISO8601 string.
- `seasonNumber`, `episodeNumber` — nullable int.
- `autoNotify` — boolean (`true` | `false`).

### `quickadd.csv`

Columns: `tmdbId`, `type`, `seasonNumber`, `episodeNumber`, `insertedAt`, `airDate`, `title`, `posterPath`

- `tmdbId` — int.
- `type` — `movie` | `tv`.
- `seasonNumber`, `episodeNumber` — nullable int; for TV, the next unseen episode.
- `insertedAt` — ISO8601 string, when the entry was created.
- `airDate` — nullable ISO8601 string, air date of the episode or movie.
- `title`, `posterPath` — nullable strings, metadata snapshot at insertion time.

### `lists.csv`

Columns: `listName`, `tmdbId`, `type`, `title`, `position`

- `listName` — string, the list the item belongs to.
- `tmdbId` — int.
- `type` — `movie` | `tv`.
- `title` — string.
- `position` — int, the intended ordering within the list (see format notes).

### `optouts.csv`

Columns: `tmdbId`, `seasonNumber`, `episodeNumber`, `optedOutAt`

- `tmdbId` — int, the excluded series.
- `seasonNumber`, `episodeNumber` — nullable int; the excluded episode, or empty
  for the whole series.
- `optedOutAt` — ISO8601 string, when the user excluded it (the archive's
  `exportedAt` when missing).

Added without a version bump: older apps skip the unknown entry, and archives
without it import no opt-out.

### `rewatch.csv`

Columns: `tmdbId`, `rewatchStart`

- `tmdbId` — int, the rewatched series (TMDB id, or negative local id for a
  manual series).
- `rewatchStart` — ISO8601 string, the start of the active rewatch cycle.

Optional file: it is only present when at least one series is in an active
rewatch cycle, and an archive without it imports no rewatch start. Its rows
are skipped with a warning when `tmdbId` is missing or not an integer, or
`rewatchStart` is not a date.

Import rules: **replace** replaces every stored rewatch start with the rows of
the file; **append** and **merge** keep, per series, the most recent of the
stored and the imported start. Negative manual local ids are remapped like the
other collections.

Added without a version bump: older apps skip the unknown entry, and archives
without it import no rewatch cycle.

### `early_release.csv`

Columns: `tmdbId`, `leadDays`

- `tmdbId` — int, the series (TMDB id, or negative local id for a manual
  series).
- `leadDays` — int, how many days before their air date the series' episodes
  count as available ("episodes available early").

Optional file: it is only present when at least one series has the early
release lead, and an archive without it imports no lead. Its rows are skipped
with a warning when `tmdbId` is missing or not an integer, or `leadDays` is
not a positive integer.

Import rules: **replace** replaces every stored early-release lead with the
rows of the file; **append** and **merge** keep, per series, the imported lead
when the file carries one and the local lead otherwise. Negative manual local
ids are remapped like the other collections.

Added without a version bump: older apps skip the unknown entry, and archives
without it import no early release.

### `manualmedia.csv`

Columns: `localId`, `kind`, `title`, `originalTitle`, `overview`, `releaseDate`, `runtime`, `seasons`, `posterPath`, `genres`, `originCountries`, `sourceUrl`, `sourceProvider`, `createdAt`, `updatedAt`

- `localId` — negative integer (`< 0`). On append/merge import, a row whose
  `localId` and `createdAt` match a local item is the same item (e.g. an own
  backup re-imported): it is not duplicated and keeps its id. Other colliding
  IDs are reassigned to negative IDs unused both locally and in the file, and
  all references in `seen.csv`, `likes.csv`, `lists.csv`, `quickadd.csv`,
  `notifications.csv`, `optouts.csv`, and `rewatch.csv` are updated
  accordingly.
- `kind` — `movie` | `tv` | `video` | `videoSeries`.
- `title` — string.
- `originalTitle`, `overview`, `releaseDate`, `sourceUrl`, `sourceProvider` — nullable strings.
- `runtime` — nullable int, minutes.
- `seasons` — nullable pipe-separated list of positive episode counts per season.
- `posterPath` — nullable HTTP(S) URL. Images picked from the device gallery
  (stored under `manual_posters/` in the app documents) are not exported: a
  backup restored elsewhere loses them.
- `genres`, `originCountries` — nullable pipe-separated lists of strings.
- `createdAt`, `updatedAt` — ISO8601 strings.

Added without a version bump: older apps skip the unknown entry, and archives
without it import no manual media.

### `manualepisodes.csv`

Episodes of manual video series (`kind = videoSeries`); always season 1. Only
written when at least one manual media has episodes.

Columns: `localId`, `episodeNumber`, `title`, `sourceUrl`, `runtime`, `releaseDate`, `thumbnailUrl`

- `localId` — negative integer (`< 0`), the series the episode belongs to, as in
  `manualmedia.csv`.
- `episodeNumber` — positive int, 1-based.
- `title`, `sourceUrl`, `releaseDate`, `thumbnailUrl` — nullable strings.
- `runtime` — nullable int, minutes.

On import, rows are attached to their `ManualMediaModel` by `localId` and
sorted by `episodeNumber`. A row whose `localId` matches no manual media row is
skipped with a warning. Added without a version bump: older apps skip the
unknown entry, and archives without it import series without episodes.

### `books.csv`

Columns: `source`, `sourceId`, `isbn13`, `title`, `authors`, `authorIds`, `coverUrl`, `firstPublishYear`, `pageCount`, `pageCountIsManual`, `status`, `currentPage`, `addedAt`, `updatedAt`, `seriesName`, `seriesPosition`, `subjects`, `linkedMedia`

- `source`, `sourceId` — strings, required; together they identify the book
  (`openlibrary` + work key such as `OL893415W`, `isbn` + ISBN-13, `google` +
  volume id such as `zyTCAlFPjgYC`, or `manual` + local id). `google` was
  added without a version bump: older apps import such a book as stored, they
  only cannot refresh it from its source.
- `isbn13`, `coverUrl`, `seriesName` — nullable strings.
- `title` — string, required.
- `authors`, `authorIds`, `subjects` — nullable pipe-separated lists of strings.
- `firstPublishYear`, `pageCount` — nullable int (`pageCount` ≤ 0 is read as
  unknown).
- `pageCountIsManual` — boolean.
- `status` — `toRead` | `reading` | `read`.
- `currentPage` — int ≥ 0 (empty = 0), clamped to `pageCount` on import.
- `addedAt`, `updatedAt` — ISO8601 strings (the archive's `exportedAt` when
  empty).
- `seriesPosition` — nullable decimal (tome number).
- `linkedMedia` — nullable pipe-separated list of `tmdbId:type` (`438631:movie`).
  Only **manual** links picked by the user are exported; adaptations found on
  Wikidata are cached locally and never written to the library.

### `book_reads.csv`

Columns: `source`, `sourceId`, `finishedAt`

- `source`, `sourceId` — the book read, as in `books.csv`.
- `finishedAt` — ISO8601 string, required.

Both files were added without a version bump: older apps skip entries of
unknown names (see Validation), so an archive with books still imports there,
without its books.

## Validation

- The archive is rejected as a whole (nothing is imported) when it is not a
  readable ZIP, contains none of the files above, has more than 64 entries, has
  an entry larger than 64 MiB uncompressed, contains a non-UTF-8 or malformed
  CSV, or has an unsupported `version`.
- Individual rows are skipped, and reported as warnings in the import preview
  (`<file> row <line>: <reason>`), when `tmdbId` is missing or not a positive
  integer, `type` is not `movie` / `tv` (all files but `optouts.csv`), `seenDate` (seen) is missing or not a
  date, or `listName` (lists) is empty. Blank lines are ignored.
- Rewatch rows are skipped with a warning when `tmdbId` is missing or not an
  integer, or `rewatchStart` is not a date.
- Book rows are skipped with a warning when `source`, `sourceId` or `title` is
  missing, `status` is unknown, `currentPage` is negative or not an integer,
  `pageCount` is not an integer, or `addedAt` / `updatedAt` is not a date. Read
  rows are skipped with a warning when the book key is missing or `finishedAt`
  is not a date.
- Entries with unknown names are ignored.

## Import semantics

Imports are processed in a fixed order: manual media, seen, likes, notifications, quick
add, lists, opt-outs, books, book reads, then rewatch starts, which are applied after the
database import (outside its transaction). Importing an opt-out removes the quick-add entries it excludes.
A category is only imported when its CSV file is present in the archive.

- **append** — insert everything as-is, no deduplication.
- **replace** — clear the target category, then insert. Because a category is only
  processed when present in the archive, **only the categories present in the
  archive are cleared**; an omitted (empty) category leaves existing data intact
  even in replace mode.
- **merge** — deduplicate per item by these keys:
  - Seen: `(tmdbId, type, seasonNumber, episodeNumber)` plus a `seenDate` window of
    ±1 second (for movies `seasonNumber` and `episodeNumber` are empty).
  - Likes: `(tmdbId, type)`.
  - Notifications: `(tmdbId, type)`.
  - Quick add: `(tmdbId, seasonNumber, episodeNumber)`.
  - Opt-outs: `(tmdbId, seasonNumber, episodeNumber)`.
  - Rewatch starts: per series, the most recent start is kept (append behaves
    the same).
  - Lists: behaves the same as append; duplicates are resolved by
    `(tmdbId, type, listName)`.
  - Books: `(source, sourceId)`; the local book keeps its metadata and takes the
    imported page and status only when they are further (higher page, then
    `read` > `reading` > `toRead` at the same page).
  - Book reads: same book and `finishedAt` within ±1 second.

Books are unique by `(source, sourceId)` in every mode: append keeps an existing
book unchanged (its reads are still appended). Replace clears books **and**
their reads only when `books.csv` is present. A read is attached to the book of
the same key, from the archive or already local, and silently skipped when there
is none.

## Format notes

- **List ordering (`position`) is not restored on import.** Items are re-ordered on
  import (in file order), so the `position` column is exported for reference only
  and is not authoritative across a round-trip.
- **Seen `runtime` and `genres` are optional.** When absent from an imported seen
  row, the importing app may attempt to backfill them from remote data; this can
  make a seen-only import require network access.
