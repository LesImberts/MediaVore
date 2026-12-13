import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:mediavore/core/di/locator_lookup.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_author.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_repository.dart';
import 'package:mediavore/features/books/domain/services/library_book_index.dart';
import 'package:mediavore/features/books/presentation/pages/book_detail_page.dart';
import 'package:mediavore/features/books/presentation/utils/adaptation_titles.dart';
import 'package:mediavore/features/books/presentation/widgets/adaptation_list.dart';
import 'package:mediavore/features/books/presentation/widgets/adaptation_navigation.dart';
import 'package:mediavore/features/books/presentation/widgets/book_cover.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

/// Page of an Open Library author: photo, biography, bibliography and the
/// adaptations of their works.
///
/// Opened from the author names of a book page. Every dependency is optional
/// so widget tests can run without the service locator.
class AuthorPage extends StatefulWidget {
  const AuthorPage({
    super.key,
    required this.authorKey,
    required this.name,
    this.repository,
    this.adaptationRepository,
    this.libraryRepository,
    this.mediaRepository,
  });

  /// Open Library author key (`/authors/OL23919A`).
  final String authorKey;

  /// Name shown before the remote details arrive.
  final String name;

  final BookRepository? repository;
  final AdaptationRepository? adaptationRepository;
  final BookLibraryRepository? libraryRepository;
  final MediaRepository? mediaRepository;

  /// Number of works queried for adaptations: each one reads the adaptation
  /// cache, so this bounds the work while staying polite with the backing
  /// services.
  static const int adaptationWorkLimit = 12;

  static Future<void> show(
    BuildContext context, {
    required String authorKey,
    required String name,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AuthorPage(authorKey: authorKey, name: name),
      ),
    );
  }

  @override
  State<AuthorPage> createState() => _AuthorPageState();
}

class _AuthorPageState extends State<AuthorPage> {
  late final BookRepository? _repository;
  late final AdaptationRepository? _adaptationRepository;
  late final BookLibraryRepository? _libraryRepository;
  late final MediaRepository? _mediaRepository;

  BookAuthor? _author;
  List<Book> _works = const [];
  List<AdaptationLink> _adaptations = const [];

  /// Library index, so works of the author can reuse the book's manual links
  /// and cached adaptations and show their reading state by key or ISBN.
  LibraryBookIndex _library = LibraryBookIndex.from(const []);

  /// Library books whose `authorIds` mention this author, whatever key their
  /// work is stored under (a work `OL…W`, an edition `OL…M` or an ISBN). Their
  /// manual links and cached adaptations are merged into the page without the
  /// `adaptationWorkLimit` cap, which only bounds the remote works list.
  final List<LibraryBook> _libraryBooksOfAuthor = [];

  bool _loading = true;
  bool _adaptationsLoading = false;
  bool _bioExpanded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? locateOrNull<BookRepository>();
    _adaptationRepository =
        widget.adaptationRepository ?? locateOrNull<AdaptationRepository>();
    _libraryRepository =
        widget.libraryRepository ?? locateOrNull<BookLibraryRepository>();
    _mediaRepository =
        widget.mediaRepository ?? locateOrNull<MediaRepository>();
    _load();
  }

  Future<void> _load() async {
    final repository = _repository;
    if (repository == null) {
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final author = await repository.fetchAuthor(widget.authorKey);
      final works = await repository.fetchAuthorWorks(widget.authorKey);
      if (!mounted) return;
      setState(() {
        _author = author;
        _works = works;
        _loading = false;
        _failed = author == null && works.isEmpty;
      });
      await _loadLibraryState();
      await _loadAdaptations();
    } catch (error) {
      debugPrint('AuthorPage: load failed: $error');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _loadLibraryState() async {
    final repository = _libraryRepository;
    if (repository == null) return;
    try {
      final books = await repository.getBooks();
      if (!mounted) return;
      final authorKey = BookSources.normalizeOpenLibraryKey(widget.authorKey);
      setState(() {
        _library = LibraryBookIndex.from(books);
        _libraryBooksOfAuthor
          ..clear()
          ..addAll([
            if (authorKey != null)
              for (final b in books)
                if (b.authorIds.any(
                  (id) => BookSources.normalizeOpenLibraryKey(id) == authorKey,
                ))
                  b,
          ]);
      });
    } catch (error) {
      debugPrint('AuthorPage: library state failed: $error');
    }
  }

  Future<void> _loadAdaptations() async {
    final repository = _adaptationRepository;
    if (repository == null) return;
    final candidates = [
      for (final work in _works)
        if (work.openLibraryKey != null) work,
    ].take(AuthorPage.adaptationWorkLimit).toList();
    final libraryBooks = List<LibraryBook>.of(_libraryBooksOfAuthor);
    if (candidates.isEmpty && libraryBooks.isEmpty) return;
    setState(() => _adaptationsLoading = true);

    final results = await Future.wait([
      for (final work in candidates) _adaptationsOf(repository, work),
      for (final book in libraryBooks)
        _adaptationsOfLibraryBook(repository, book),
    ]);
    if (!mounted) return;

    final byKey = <String, AdaptationLink>{};
    for (final links in results) {
      for (final link in links) {
        byKey.putIfAbsent(link.encoded, () => link);
      }
    }
    final adaptations = byKey.values.toList()
      ..sort((a, b) {
        final yearA = a.year ?? 9999;
        final yearB = b.year ?? 9999;
        if (yearA != yearB) return yearA.compareTo(yearB);
        return (a.title ?? '').compareTo(b.title ?? '');
      });
    final mediaRepository = _mediaRepository;
    final completed = mediaRepository == null
        ? adaptations
        : await completeAdaptationTitles(adaptations, mediaRepository);
    if (!mounted) return;
    setState(() {
      _adaptations = completed;
      _adaptationsLoading = false;
    });
  }

  Future<List<AdaptationLink>> _adaptationsOf(
    AdaptationRepository repository,
    Book work,
  ) async {
    try {
      final book = _libraryBookOf(work);
      if (book != null) {
        // The book's manual links live in `LibraryBook.linkedMedia`; only
        // the cache is read, so this passive page never queries Wikidata.
        return await repository.adaptationsOfBook(book, onlyCached: true);
      }
      final key = BookSources.keyOf(work);
      if (key == null) return const [];
      return await repository.adaptationsOfSource(
        source: key.$1,
        sourceId: key.$2,
        isbn13: work.isbn,
        onlyCached: true,
      );
    } catch (error) {
      debugPrint('AuthorPage: adaptations failed for ${work.title}: $error');
      return const [];
    }
  }

  Future<List<AdaptationLink>> _adaptationsOfLibraryBook(
    AdaptationRepository repository,
    LibraryBook book,
  ) async {
    try {
      // Manual links win over the Wikidata cache, which is only read here:
      // opening the page never triggers a live SPARQL request.
      return await repository.adaptationsOfBook(book, onlyCached: true);
    } catch (error) {
      debugPrint('AuthorPage: adaptations failed for ${book.title}: $error');
      return const [];
    }
  }

  LibraryBook? _libraryBookOf(Book work) => _library.lookup(work);

  bool _isRead(Book work) {
    final book = _library.lookup(work);
    return book != null && book.readCount > 0;
  }

  bool _isInLibrary(Book work) => _library.contains(work);

  bool _isSeen(AdaptationLink link) {
    final seen = Provider.of<SearchProvider?>(
      context,
      listen: false,
    )?.seenItems;
    if (seen == null) return false;
    return seen.any((s) => s.tmdbId == link.tmdbId && s.type == link.type);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final theme = Theme.of(context);
    final author = _author;
    final name = author?.name.isNotEmpty == true ? author!.name : widget.name;
    final readCount = _works.where(_isRead).length;
    final seenCount = _adaptations.where(_isSeen).length;
    final progressTotal = _works.length + _adaptations.length;

    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed && author == null
            ? _ErrorState(onRetry: _load)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _AuthorHeader(
                    name: name,
                    photoUrl: author?.photoUrl,
                    birthDate: author?.birthDate,
                    deathDate: author?.deathDate,
                    progressLabel: progressTotal == 0
                        ? null
                        : l10n.authorProgressCount(
                            readCount + seenCount,
                            progressTotal,
                          ),
                  ),
                  if (author?.bio != null &&
                      author!.bio!.trim().isNotEmpty) ...[
                    const SizedBox(height: 24),
                    SectionHeader(title: l10n.authorBiography),
                    const SizedBox(height: 8),
                    Text(
                      author.bio!,
                      maxLines: _bioExpanded ? null : 4,
                      overflow: _bioExpanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () =>
                            setState(() => _bioExpanded = !_bioExpanded),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: Text(
                          _bioExpanded
                              ? l10n.detailReadLess
                              : l10n.detailReadMore,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SectionHeader(title: l10n.authorBibliography),
                  const SizedBox(height: 8),
                  if (_works.isEmpty)
                    Text(
                      l10n.authorNoWorks,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.text2,
                      ),
                    )
                  else
                    for (final work in _works)
                      _WorkRow(
                        book: work,
                        read: _isRead(work),
                        inLibrary: _isInLibrary(work),
                        onTap: () =>
                            BookDetailPage.showRemoteBook(context, work),
                      ),
                  if (_adaptationRepository != null) ...[
                    const SizedBox(height: 24),
                    SectionHeader(title: l10n.authorAdaptations),
                    if (_adaptationsLoading && _adaptations.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else if (_adaptations.isEmpty)
                      Text(
                        l10n.bookAdaptationEmpty,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.text2,
                        ),
                      )
                    else
                      AdaptationList(
                        links: _adaptations,
                        onOpen: (link) =>
                            openAdaptationLink(context, link, _mediaRepository),
                        isSeen: _isSeen,
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _AuthorHeader extends StatelessWidget {
  const _AuthorHeader({
    required this.name,
    required this.photoUrl,
    required this.birthDate,
    required this.deathDate,
    required this.progressLabel,
  });

  final String name;
  final String? photoUrl;
  final String? birthDate;
  final String? deathDate;
  final String? progressLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final dates = [birthDate, deathDate].whereType<String>().join(' – ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AuthorPhoto(name: name, photoUrl: photoUrl),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: theme.textTheme.headlineSmall),
              if (dates.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  dates,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.text2,
                  ),
                ),
              ],
              if (progressLabel != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.book.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    progressLabel!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.book,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AuthorPhoto extends StatelessWidget {
  const _AuthorPhoto({required this.name, required this.photoUrl});

  final String name;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final url = photoUrl;
    final placeholder = Container(
      width: 96,
      height: 96,
      color: colors.placeholder,
      alignment: Alignment.center,
      child: Text(
        _initials(name),
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: colors.text2,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url == null || Platform.environment.containsKey('FLUTTER_TEST')
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url,
              width: 96,
              height: 96,
              fit: BoxFit.cover,
              errorWidget: (context, url, error) => placeholder,
            ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}

class _WorkRow extends StatelessWidget {
  const _WorkRow({
    required this.book,
    required this.read,
    required this.inLibrary,
    required this.onTap,
  });

  final Book book;
  final bool read;
  final bool inLibrary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.appColors;
    final year = book.publishYear;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCover(title: book.title, coverUrl: book.coverUrl, width: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book.title, style: theme.textTheme.titleSmall),
                  if (year != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '$year',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.text2,
                      ),
                    ),
                  ],
                  if (read || inLibrary) ...[
                    const SizedBox(height: 4),
                    Text(
                      read ? l10n.bookStatusRead : l10n.bookStatusToRead,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: read ? colors.success : colors.text2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 48, color: colors.text2),
            const SizedBox(height: 12),
            Text(
              l10n.authorLoadFailed,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.text2),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: onRetry,
              child: Text(l10n.commonRetry),
            ),
          ],
        ),
      ),
    );
  }
}
