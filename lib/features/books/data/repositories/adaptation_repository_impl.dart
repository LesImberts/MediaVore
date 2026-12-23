import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/l10n/locale_service.dart';
import 'package:mediavore/features/books/data/datasources/adaptation_cache.dart';
import 'package:mediavore/features/books/data/datasources/wikidata_data_source.dart';
import 'package:mediavore/features/books/data/models/wikidata_models.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/entities/source_book_link.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/services/isbn.dart';

/// Wikidata-backed implementation of [AdaptationRepository].
///
/// Manual links stored on the book win over Wikidata; results are cached so a
/// page opening offline still shows what was already known. A network failure
/// is logged but not cached, so the query is retried on the next visit once
/// back online; any other failure stays silent (a debug log) with a cache
/// entry kept for [AdaptationCache.failureTtl].
@LazySingleton(as: AdaptationRepository)
class AdaptationRepositoryImpl implements AdaptationRepository {
  final WikidataDataSource _wikidata;
  final AdaptationCache _cache;
  final BookLibraryRepository _library;
  final LocaleService _locale;

  AdaptationRepositoryImpl({
    required WikidataDataSource wikidataDataSource,
    required AdaptationCache cache,
    required BookLibraryRepository libraryRepository,
    required LocaleService localeService,
  }) : _wikidata = wikidataDataSource,
       _cache = cache,
       _library = libraryRepository,
       _locale = localeService;

  @override
  Future<List<AdaptationLink>> adaptationsOfBook(
    LibraryBook book, {
    bool onlyCached = false,
  }) async {
    final manual = manualLinksOf(book.linkedMedia);
    if (manual.isNotEmpty) return manual;
    return adaptationsOfSource(
      source: book.source,
      sourceId: book.sourceId,
      isbn13: book.isbn13,
      onlyCached: onlyCached,
    );
  }

  @override
  Future<List<AdaptationLink>> adaptationsOfSource({
    required String source,
    required String sourceId,
    String? isbn13,
    bool onlyCached = false,
  }) async {
    final workId = _openLibraryWorkIdOf(source, sourceId);
    final normalizedIsbn = _isbnOf(source, sourceId, isbn13);
    if (workId == null && normalizedIsbn == null) return const [];

    final key = AdaptationCache.adaptationsKey(
      workId: workId,
      isbn13: normalizedIsbn,
    );
    final cached = _cache.readAdaptations(key);
    if (cached != null) {
      return cached.failed ? const [] : _linksOf(cached.adaptations);
    }
    if (onlyCached) return const [];

    try {
      final adaptations = await _wikidata.findAdaptations(
        openLibraryWorkId: workId,
        isbn13: normalizedIsbn,
        language: _locale.current.code,
      );
      await _cache.writeAdaptations(key, adaptations);
      return _linksOf(adaptations);
    } on NetworkException catch (error) {
      // No connectivity yet: do not record a failure, so the page shows the
      // adaptations again as soon as the network is back.
      debugPrint('AdaptationRepository: Wikidata adaptations failed: $error');
      return const [];
    } catch (error) {
      debugPrint('AdaptationRepository: Wikidata adaptations failed: $error');
      await _cache.writeAdaptationsFailure(key);
      return const [];
    }
  }

  @override
  Future<List<SourceBookLink>> sourceBooksOfMedia(
    int tmdbId,
    MediaType type,
  ) async {
    if (tmdbId <= 0 || (type != MediaType.movie && type != MediaType.tv)) {
      return const [];
    }

    final known = <String>{};
    final result = <SourceBookLink>[];

    bool add(SourceBookLink link) {
      final keys = <String>{
        '${link.source}:${link.sourceId}',
        if (link.source == BookSources.openLibrary) 'ol:${link.sourceId}',
        if (link.isbn13 != null) 'isbn:${link.isbn13}',
      };
      if (keys.any(known.contains)) return false;
      known.addAll(keys);
      result.add(link);
      return true;
    }

    final encoded = '$tmdbId:${type.name}';
    for (final book in await _library.getBooks()) {
      if (!book.linkedMedia.contains(encoded)) continue;
      add(
        SourceBookLink(
          source: book.source,
          sourceId: book.sourceId,
          title: book.title,
          isbn13: book.isbn13,
          year: book.firstPublishYear,
          inLibrary: true,
        ),
      );
    }

    final key = AdaptationCache.sourceBooksKey(tmdbId, type);
    final cached = _cache.readSourceBooks(key);
    final List<WikidataBook> books;
    if (cached != null) {
      books = cached.failed ? const [] : cached.books;
    } else {
      try {
        books = await _wikidata.findSourceBooks(
          tmdbId: tmdbId,
          isTv: type == MediaType.tv,
          language: _locale.current.code,
        );
        await _cache.writeSourceBooks(key, books);
      } on NetworkException catch (error) {
        // No connectivity yet: do not record a failure, so the source books
        // show up again as soon as the network is back.
        debugPrint(
          'AdaptationRepository: Wikidata source books failed: $error',
        );
        return result;
      } catch (error) {
        debugPrint(
          'AdaptationRepository: Wikidata source books failed: $error',
        );
        await _cache.writeSourceBooksFailure(key);
        return result;
      }
    }

    for (final book in books) {
      final link = _sourceBookLinkOf(book);
      if (link != null) add(link);
    }
    return result;
  }

  @override
  Future<LibraryBook> addManualLink(int bookId, int tmdbId, MediaType type) =>
      _library.addLinkedMedia(bookId, tmdbId, type);

  @override
  Future<LibraryBook> removeManualLink(
    int bookId,
    int tmdbId,
    MediaType type,
  ) => _library.removeLinkedMedia(bookId, tmdbId, type);

  /// Parses the `id:type` entries stored in `LibraryBook.linkedMedia`.
  @visibleForTesting
  static List<AdaptationLink> manualLinksOf(List<String> linkedMedia) {
    final links = <AdaptationLink>[];
    final seen = <String>{};
    for (final raw in linkedMedia) {
      final parts = raw.split(':');
      if (parts.length != 2) continue;
      final tmdbId = int.tryParse(parts[0]);
      final type = switch (parts[1]) {
        'movie' => MediaType.movie,
        'tv' => MediaType.tv,
        _ => null,
      };
      if (tmdbId == null || tmdbId <= 0 || type == null) continue;
      if (!seen.add('$tmdbId:${type.name}')) continue;
      links.add(AdaptationLink(tmdbId: tmdbId, type: type, manual: true));
    }
    return links;
  }

  static List<AdaptationLink> _linksOf(List<WikidataAdaptation> adaptations) =>
      [
        for (final adaptation in adaptations)
          AdaptationLink(
            tmdbId: adaptation.tmdbId,
            type: adaptation.isTv ? MediaType.tv : MediaType.movie,
            title: adaptation.label,
            year: adaptation.year,
          ),
      ];

  static SourceBookLink? _sourceBookLinkOf(WikidataBook book) {
    final String source;
    final String sourceId;
    final workId = book.openLibraryWorkId;
    final editionId = book.openLibraryEditionId;
    final isbn13 = book.isbn13;
    if (workId != null && workId.isNotEmpty) {
      source = BookSources.openLibrary;
      sourceId = workId;
    } else if (editionId != null && editionId.isNotEmpty) {
      source = BookSources.openLibrary;
      sourceId = editionId;
    } else if (isbn13 != null && isbn13.isNotEmpty) {
      source = BookSources.isbn;
      sourceId = isbn13;
    } else {
      return null;
    }
    return SourceBookLink(
      source: source,
      sourceId: sourceId,
      title: book.label,
      isbn13: isbn13,
      year: book.year,
    );
  }

  static String? _openLibraryWorkIdOf(String source, String sourceId) {
    if (source != BookSources.openLibrary) return null;
    final key = BookSources.normalizeOpenLibraryKey(sourceId);
    return key != null && key.endsWith('W') ? key : null;
  }

  static String? _isbnOf(String source, String sourceId, String? isbn13) {
    final fromField = Isbn.toIsbn13(isbn13);
    if (fromField != null) return fromField;
    if (source == BookSources.isbn) {
      return Isbn.toIsbn13(sourceId);
    }
    return null;
  }
}
