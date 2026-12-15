import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/di/locator_lookup.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/formatters.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';
import 'package:mediavore/core/widgets/app_tap_target.dart';
import 'package:mediavore/core/widgets/media_kind.dart';
import 'package:mediavore/core/widgets/media_progress_bar.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/core/widgets/type_chip.dart';
import 'package:mediavore/features/books/domain/entities/adaptation_link.dart';
import 'package:mediavore/features/books/domain/entities/book.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/domain/entities/library_book.dart';
import 'package:mediavore/features/books/domain/repositories/adaptation_repository.dart';
import 'package:mediavore/features/books/domain/repositories/book_library_repository.dart';
import 'package:mediavore/features/books/domain/services/book_progress_rules.dart';
import 'package:mediavore/features/books/domain/services/mixed_saga_resolver.dart';
import 'package:mediavore/features/books/domain/services/series_name.dart';
import 'package:mediavore/features/books/presentation/pages/author_page.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/books/presentation/utils/adaptation_titles.dart';
import 'package:mediavore/features/books/presentation/widgets/adaptation_list.dart';
import 'package:mediavore/features/books/presentation/widgets/adaptation_media_picker.dart';
import 'package:mediavore/features/books/presentation/widgets/adaptation_navigation.dart';
import 'package:mediavore/features/books/presentation/widgets/book_cover.dart';
import 'package:mediavore/features/books/presentation/widgets/mixed_saga_section.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/media_details/presentation/widgets/seen_manager.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:provider/provider.dart';

/// Book detail page: cover, status, page progress and reads.
///
/// Pushed on the navigation stack (back returns to the caller). A book not
/// yet in the library shows the « + À lire | ▾ » add button instead of the
/// progress controls; the page follows the library entry live, so adding,
/// undoing or changing the book elsewhere updates it.
class BookDetailPage extends StatefulWidget {
  const BookDetailPage({
    super.key,
    required this.source,
    required this.sourceId,
    this.remote,
    this.initial,
    this.repository,
    this.adaptationRepository,
    this.mediaRepository,
    this.focusPage = false,
  });

  /// Key of the book (see `BookSources`).
  final String source;
  final String sourceId;

  /// Remote metadata, used to display and add a book not in the library.
  final Book? remote;

  /// Library entry known by the caller, shown until the first emission.
  final LibraryBook? initial;

  /// Defaults to the repository of the [BookLibraryProvider] in scope, else
  /// the registered [BookLibraryRepository].
  final BookLibraryRepository? repository;

  /// Defaults to the registered [AdaptationRepository]; optional so widget
  /// tests can run without one.
  final AdaptationRepository? adaptationRepository;

  /// Defaults to the registered [MediaRepository]; used to pick a film or
  /// series and to complete manual links from the cache.
  final MediaRepository? mediaRepository;

  /// Puts the focus in the current page field on opening (« mettre à jour
  /// la page » from Home).
  final bool focusPage;

  static const String routeName = '/book_details';

  /// Opens the page of a book of the library.
  static Future<void> showLibraryBook(
    BuildContext context,
    LibraryBook book, {
    bool focusPage = false,
  }) {
    return _push(
      context,
      BookDetailPage(
        source: book.source,
        sourceId: book.sourceId,
        initial: book,
        focusPage: focusPage,
      ),
    );
  }

  /// Opens the page of a remote [book] (e.g. a search result). Returns
  /// without opening when the book has no usable key.
  static Future<void> showRemoteBook(BuildContext context, Book book) async {
    final key = BookSources.keyOf(book);
    if (key == null) return;
    await _push(
      context,
      BookDetailPage(source: key.$1, sourceId: key.$2, remote: book),
    );
  }

  /// Opens the page of a book by its `(source, sourceId)` key, with optional
  /// remote metadata for a book that is not in the library yet.
  static Future<void> showSource(
    BuildContext context, {
    required String source,
    required String sourceId,
    Book? remote,
  }) {
    return _push(
      context,
      BookDetailPage(source: source, sourceId: sourceId, remote: remote),
    );
  }

  static Future<void> _push(BuildContext context, BookDetailPage page) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (_) => page,
      ),
    );
  }

  @override
  State<BookDetailPage> createState() => _BookDetailPageState();
}

/// Snapshot of what an undo must restore.
typedef _Snapshot = ({
  BookStatus status,
  int currentPage,
  DateTime updatedAt,
  Set<int> readIds,
});

class _BookDetailPageState extends State<BookDetailPage> {
  late final BookLibraryRepository _repository;
  late final AdaptationRepository? _adaptationRepository;
  StreamSubscription<LibraryBook?>? _subscription;
  LibraryBook? _book;
  bool _loaded = false;
  final _pageController = TextEditingController();
  final _pageFocus = FocusNode();

  /// Films and series linked to the book, manual links first.
  List<AdaptationLink> _adaptations = const [];
  bool _adaptationsLoading = false;
  bool _adaptationsLoaded = false;

  /// Manual links already refreshed after a change made on this page.
  List<String> _knownLinkedMedia = const [];

  /// Mixed book/film saga of the cycle, loaded without blocking the page.
  MixedSaga? _mixedSaga;
  late final MixedSagaResolver? _mixedSagaResolver;

  /// Latest saga request: an older answer never overwrites a newer one.
  int _mixedSagaRequest = 0;

  /// Tail of the queue of progress changes: each one starts from the result
  /// of the previous one, so fast taps never compute from a stale page.
  Future<void> _pending = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ??
        Provider.of<BookLibraryProvider?>(context, listen: false)?.repository ??
        locator<BookLibraryRepository>();
    _adaptationRepository =
        widget.adaptationRepository ?? locateOrNull<AdaptationRepository>();
    _mixedSagaResolver = locateOrNull<MixedSagaResolver>();
    _book = widget.initial;
    _knownLinkedMedia = widget.initial?.linkedMedia ?? const [];
    _loaded = widget.initial != null;
    _syncPageField();
    if (widget.initial != null) _loadAdaptations();
    if (widget.initial != null) unawaited(_loadMixedSaga());
    if (widget.focusPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pageFocus.requestFocus();
      });
    }
    _subscription = _repository
        .watchBook(widget.source, widget.sourceId, isbn13: widget.remote?.isbn)
        .listen(
          (book) {
            if (!mounted) return;
            final manualChanged = !listEquals(
              book?.linkedMedia ?? const [],
              _knownLinkedMedia,
            );
            setState(() {
              _book = book;
              _loaded = true;
              if (book != null) _knownLinkedMedia = book.linkedMedia;
            });
            _syncPageField();
            if (book != null && (!_adaptationsLoaded || manualChanged)) {
              _loadAdaptations();
            }
            unawaited(_loadMixedSaga());
          },
          onError: (Object error) =>
              debugPrint('BookDetailPage: watch failed: $error'),
        );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _pageController.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  /// Mirrors the current page in the input, unless the user is typing.
  void _syncPageField() {
    final page = _book?.currentPage;
    if (page == null || _pageFocus.hasFocus) return;
    _pageController.text = '$page';
  }

  // ---------------------------------------------------------------- actions

  _Snapshot _snapshot(LibraryBook book) => (
    status: book.status,
    currentPage: book.currentPage,
    updatedAt: book.updatedAt,
    readIds: {for (final r in book.reads) r.id},
  );

  /// Runs a progress change, then reports it with « Annuler », which removes
  /// the reads it added and restores the previous status and page.
  ///
  /// Changes are queued: each reads the book as left by the previous one.
  Future<void> _change(
    Future<LibraryBook> Function(LibraryBook book) action,
    String Function(LibraryBook before, LibraryBook after) message,
  ) {
    final next = _pending.then((_) => _applyChange(action, message));
    _pending = next;
    return next;
  }

  Future<void> _applyChange(
    Future<LibraryBook> Function(LibraryBook book) action,
    String Function(LibraryBook before, LibraryBook after) message,
  ) async {
    final before = _book;
    if (before == null || !mounted) return;
    final snapshot = _snapshot(before);
    final LibraryBook after;
    try {
      after = await action(before);
    } catch (e) {
      debugPrint('BookDetailPage: change failed: $e');
      return;
    }
    if (!mounted) return;
    // Do not wait for the stream: the next queued change starts from here.
    setState(() => _book = after);
    final l10n = context.l10n;
    final added = [
      for (final r in after.reads)
        if (!snapshot.readIds.contains(r.id)) r.id,
    ];
    if (after.status == snapshot.status &&
        after.currentPage == snapshot.currentPage &&
        added.isEmpty) {
      return;
    }
    showAppMessage(
      message(before, after),
      actionLabel: l10n.commonUndo,
      onAction: () => unawaited(_undo(before.id, snapshot, added)),
    );
  }

  Future<void> _undo(int bookId, _Snapshot snapshot, List<int> added) async {
    try {
      for (final readId in added) {
        await _repository.deleteRead(readId);
      }
      await _repository.restoreProgress(
        bookId,
        status: snapshot.status,
        currentPage: snapshot.currentPage,
        updatedAt: snapshot.updatedAt,
      );
    } catch (e) {
      debugPrint('BookDetailPage: undo failed: $e');
    }
  }

  String _statusLabel(BookStatus status) {
    final l10n = context.l10n;
    return switch (status) {
      BookStatus.toRead => l10n.bookStatusToRead,
      BookStatus.reading => l10n.bookStatusReading,
      BookStatus.read => l10n.bookStatusRead,
    };
  }

  /// Message of a page change: « Livre terminé » when it finished the book.
  String _pageMessage(LibraryBook before, LibraryBook after) =>
      after.readCount > before.readCount
      ? context.l10n.bookFinished
      : context.l10n.bookPageUpdated(after.currentPage);

  /// Advanced mode (#319): finish dates are chosen, reads are editable.
  bool get _advanced =>
      Provider.of<SettingsProvider?>(
        context,
        listen: false,
      )?.advancedTracking ??
      false;

  /// Asks for a finish date in advanced mode; `now` otherwise. `null` when
  /// the user dismissed the dialog (the change must not happen).
  Future<({DateTime? at, bool cancelled})> _finishDate(
    LibraryBook book, {
    DateTime? initial,
    String? kicker,
  }) async {
    if (!_advanced) return (at: null, cancelled: false);
    final l10n = context.l10n;
    final at = await showDateTimeEntryDialog(
      context,
      subject: book.title,
      icon: MediaKind.book.icon,
      kicker: kicker ?? l10n.bookFinishedOn,
      confirmLabel: l10n.commonSave,
      initialDate: initial ?? DateTime.now(),
    );
    return (at: at, cancelled: at == null);
  }

  Future<void> _setStatus(BookStatus status) async {
    final book = _book;
    if (book == null) return;
    DateTime? finishedAt;
    if (status == BookStatus.read && book.status != BookStatus.read) {
      final date = await _finishDate(book);
      if (date.cancelled || !mounted) return;
      finishedAt = date.at;
    }
    await _change(
      (book) => _repository.setStatus(book.id, status, finishedAt: finishedAt),
      (before, after) => after.readCount > before.readCount
          ? context.l10n.bookFinished
          : context.l10n.bookStatusChanged(_statusLabel(after.status)),
    );
  }

  /// Moves to the page [target] computes from the latest book. In advanced
  /// mode, a page that finishes the book first asks for the finish date.
  Future<void> _setPage(int Function(LibraryBook book) target) async {
    final book = _book;
    if (book == null) return;
    DateTime? finishedAt;
    final preview = BookProgressRules.applyPage(
      status: book.status,
      pageCount: book.pageCount,
      requestedPage: target(book),
    );
    if (preview.finishesReading) {
      final date = await _finishDate(book);
      if (date.cancelled || !mounted) return;
      finishedAt = date.at;
    }
    await _change(
      (book) => _repository.setCurrentPage(
        book.id,
        target(book),
        finishedAt: finishedAt,
      ),
      _pageMessage,
    );
  }

  void _stepPage(int delta) =>
      unawaited(_setPage((book) => book.currentPage + delta));

  void _submitPage(String text) {
    final page = int.tryParse(text.trim());
    _pageFocus.unfocus();
    if (page == null) {
      _syncPageField();
      return;
    }
    unawaited(
      _setPage((_) => page).whenComplete(() {
        if (mounted) _syncPageField();
      }),
    );
  }

  Future<void> _readAgain() async {
    final book = _book;
    if (book == null) return;
    final date = await _finishDate(book);
    if (date.cancelled || !mounted) return;
    await _change(
      (book) => _repository.addRead(book.id, finishedAt: date.at),
      (_, _) => context.l10n.bookReadAdded,
    );
  }

  Future<void> _editRead(LibraryBook book, BookRead read) async {
    final l10n = context.l10n;
    final at = await showDateTimeEntryDialog(
      context,
      subject: book.title,
      icon: MediaKind.book.icon,
      kicker: l10n.seenEditViewing,
      confirmLabel: l10n.commonSave,
      initialDate: read.finishedAt,
    );
    if (at == null || !mounted) return;
    try {
      await _repository.updateRead(read.id, at);
    } catch (e) {
      debugPrint('BookDetailPage: update read failed: $e');
      return;
    }
    if (mounted) showAppMessage(l10n.bookReadDateUpdated);
  }

  Future<void> _add(BookStatus status) async {
    final remote = widget.remote;
    if (remote == null) return;
    final LibraryBook added;
    try {
      added = await _repository.addBook(
        remote,
        source: widget.source,
        sourceId: widget.sourceId,
        status: status,
      );
    } catch (e) {
      debugPrint('BookDetailPage: add failed: $e');
      return;
    }
    if (!mounted) return;
    // An existing entry came back (same ISBN under another source): it was
    // not created here, so it must not be offered for removal.
    if (added.source != widget.source || added.sourceId != widget.sourceId) {
      showAppMessage(context.l10n.manualBookAlreadyInLibrary);
      return;
    }
    showAppMessage(
      context.l10n.bookAdded(_statusLabel(status)),
      actionLabel: context.l10n.commonUndo,
      onAction: () => unawaited(_repository.removeBook(added.id)),
    );
  }

  Future<void> _chooseAddStatus() async {
    final status = await showAppMenu<BookStatus>(
      context: context,
      title: context.l10n.bookAddOptions,
      items: [
        for (final s in BookStatus.values)
          AppMenuItem(value: s, label: _statusLabel(s)),
      ],
    );
    if (status != null) await _add(status);
  }

  Future<void> _openMenu(LibraryBook book) async {
    final l10n = context.l10n;
    final action = await showAppMenu<_MenuAction>(
      context: context,
      title: book.title,
      items: [
        AppMenuItem(
          value: _MenuAction.editSeries,
          label: l10n.bookEditSeries,
          icon: Icons.edit_outlined,
        ),
        AppMenuItem(
          value: _MenuAction.editPageCount,
          label: l10n.bookEditPageCount,
          icon: Icons.edit_outlined,
        ),
        if (book.reads.isNotEmpty)
          AppMenuItem(
            value: _MenuAction.deleteLastRead,
            label: l10n.bookDeleteLastRead,
            icon: Icons.history,
            danger: true,
          ),
        AppMenuItem(
          value: _MenuAction.remove,
          label: l10n.bookRemove,
          icon: Icons.delete_outline,
          danger: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _MenuAction.editSeries:
        await _editSeries(book);
      case _MenuAction.editPageCount:
        await _editPageCount(book);
      case _MenuAction.deleteLastRead:
        await _deleteRead(book.reads.last, title: l10n.bookDeleteLastRead);
      case _MenuAction.remove:
        await _remove(book);
    }
  }

  Future<void> _editPageCount(LibraryBook book) async {
    final l10n = context.l10n;
    var text = book.pageCount?.toString() ?? '';
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.bookEditPageCount,
      content: _PageCountField(initial: text, onChanged: (v) => text = v),
      actions: [
        AppDialogAction(label: l10n.commonCancel, value: false),
        AppDialogAction(label: l10n.commonSave, value: true),
      ],
    );
    final count = int.tryParse(text);
    if (!mounted || confirmed != true) return;
    if (count == null || count <= 0) {
      showAppMessage(l10n.bookPageCountInvalid);
      return;
    }
    try {
      await _repository.setPageCount(book.id, count);
    } catch (e) {
      debugPrint('BookDetailPage: page count failed: $e');
      return;
    }
    if (mounted) showAppMessage(l10n.bookPageCountUpdated);
  }

  Future<void> _editSeries(LibraryBook book) async {
    final l10n = context.l10n;
    // Cycles already present in the library, offered by autocompletion.
    final List<LibraryBook> all;
    try {
      all = await _repository.getBooks();
    } catch (e) {
      debugPrint('BookDetailPage: series cycles failed: $e');
      return;
    }
    final cycles = <String>{
      for (final b in all)
        if ((b.seriesName?.trim().isEmpty ?? true) == false)
          b.seriesName!.trim(),
    }.toList()..sort();
    if (!mounted) return;

    var name = book.seriesName ?? '';
    var position = book.seriesPosition == null
        ? ''
        : SeriesName.formatPosition(book.seriesPosition!);
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.bookEditSeries,
      content: _SeriesField(
        initialName: name,
        initialPosition: position,
        cycles: cycles,
        onNameChanged: (v) => name = v,
        onPositionChanged: (v) => position = v,
      ),
      actions: [
        AppDialogAction(label: l10n.commonCancel),
        AppDialogAction(
          label: l10n.bookSeriesRemove,
          value: false,
          danger: true,
        ),
        AppDialogAction(label: l10n.commonSave, value: true),
      ],
    );
    if (!mounted || confirmed == null) return;
    try {
      if (!confirmed) {
        // « Retirer du cycle »: an empty name clears the series.
        await _repository.setSeries(book.id, seriesName: '');
      } else {
        final trimmedName = name.trim();
        // French keyboards type a decimal comma: « 2,5 » is volume 2.5.
        final trimmedPosition = position.trim().replaceAll(',', '.');
        if (trimmedName.isEmpty) {
          showAppMessage(l10n.bookSeriesNameRequired);
          return;
        }
        final parsed = trimmedPosition.isEmpty
            ? null
            : double.tryParse(trimmedPosition);
        if (trimmedPosition.isNotEmpty && (parsed == null || parsed <= 0)) {
          showAppMessage(l10n.bookSeriesInvalid);
          return;
        }
        await _repository.setSeries(
          book.id,
          seriesName: trimmedName,
          seriesPosition: parsed,
        );
      }
    } catch (e) {
      debugPrint('BookDetailPage: series update failed: $e');
      return;
    }
    if (mounted) showAppMessage(l10n.bookSeriesUpdated);
  }

  Future<void> _deleteRead(BookRead read, {required String title}) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: title,
      message: l10n.bookDeleteReadMessage(_formatDate(read.finishedAt)),
      actions: [
        AppDialogAction(label: l10n.commonCancel, value: false),
        AppDialogAction(label: l10n.commonDelete, value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    try {
      await _repository.deleteRead(read.id);
    } catch (e) {
      debugPrint('BookDetailPage: delete read failed: $e');
      return;
    }
    if (mounted) showAppMessage(l10n.bookReadDeleted);
  }

  Future<void> _remove(LibraryBook book) async {
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.bookRemove,
      message: l10n.bookRemoveMessage(book.title),
      actions: [
        AppDialogAction(label: l10n.commonCancel, value: false),
        AppDialogAction(label: l10n.commonDelete, value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    try {
      await _repository.removeBook(book.id);
    } catch (e) {
      debugPrint('BookDetailPage: remove failed: $e');
      return;
    }
    if (!mounted) return;
    showAppMessage(l10n.bookRemoved(book.title));
    Navigator.of(context).pop();
  }

  String _formatDate(DateTime date) => Formatters.formatSeenDate(
    date,
    Localizations.localeOf(context).toLanguageTag(),
  );

  // ------------------------------------------------------------ adaptations

  /// Completes the titles of manual links from the media cache (with live
  /// details as a fallback); untitled links are left as they are.
  Future<List<AdaptationLink>> _withTitles(List<AdaptationLink> links) async {
    final mediaRepository =
        widget.mediaRepository ?? locateOrNull<MediaRepository>();
    if (mediaRepository == null) return links;
    return completeAdaptationTitles(links, mediaRepository);
  }

  Future<void> _loadAdaptations() async {
    final book = _book;
    final repository = _adaptationRepository;
    if (book == null || repository == null || _adaptationsLoading) return;
    setState(() => _adaptationsLoading = true);
    try {
      final links = await repository.adaptationsOfBook(book);
      if (!mounted) return;
      final completed = await _withTitles(links);
      if (!mounted) return;
      setState(() {
        _adaptations = completed;
        _adaptationsLoading = false;
        _adaptationsLoaded = true;
      });
    } catch (error) {
      debugPrint('BookDetailPage: adaptations failed: $error');
      if (!mounted) return;
      setState(() {
        _adaptationsLoading = false;
        _adaptationsLoaded = true;
      });
    }
  }

  /// Reloads the saga after every change of the book: a request started
  /// later always wins, so an edit of the cycle is never lost to a load
  /// already in flight.
  Future<void> _loadMixedSaga() async {
    final book = _book;
    final request = ++_mixedSagaRequest;
    final resolver = _mixedSagaResolver;
    final hasSeries = (book?.seriesName?.trim().isEmpty ?? true) == false;
    if (book == null || resolver == null || !hasSeries) {
      if (_mixedSaga != null) setState(() => _mixedSaga = null);
      return;
    }
    try {
      final saga = await resolver.forBook(book);
      if (!mounted || request != _mixedSagaRequest) return;
      setState(() => _mixedSaga = saga);
    } catch (error) {
      debugPrint('BookDetailPage: mixed saga failed: $error');
    }
  }

  Future<void> _addAdaptation() async {
    final book = _book;
    final repository = _adaptationRepository;
    final mediaRepository =
        widget.mediaRepository ?? locateOrNull<MediaRepository>();
    if (book == null || repository == null || mediaRepository == null) return;
    final item = await showAdaptationMediaPicker(context, mediaRepository);
    if (item == null || !mounted) return;
    try {
      final updated = await repository.addManualLink(
        book.id,
        item.id,
        item.mediaType,
      );
      if (!mounted) return;
      final links = await repository.adaptationsOfBook(updated);
      if (!mounted) return;
      final completed = await _withTitles(links);
      if (!mounted) return;
      setState(() {
        _adaptations = completed;
        _adaptationsLoaded = true;
        _knownLinkedMedia = updated.linkedMedia;
      });
    } catch (error) {
      debugPrint('BookDetailPage: add adaptation failed: $error');
      if (mounted) showAppMessage(context.l10n.bookAdaptationAddFailed);
    }
  }

  Future<void> _removeAdaptation(AdaptationLink link) async {
    final book = _book;
    final repository = _adaptationRepository;
    if (book == null || repository == null) return;
    try {
      final updated = await repository.removeManualLink(
        book.id,
        link.tmdbId,
        link.type,
      );
      if (!mounted) return;
      final links = await repository.adaptationsOfBook(updated);
      if (!mounted) return;
      final completed = await _withTitles(links);
      if (!mounted) return;
      setState(() {
        _adaptations = completed;
        _knownLinkedMedia = updated.linkedMedia;
      });
    } catch (error) {
      debugPrint('BookDetailPage: remove adaptation failed: $error');
    }
  }

  Future<void> _openAdaptation(AdaptationLink link) async {
    final mediaRepository =
        widget.mediaRepository ?? locateOrNull<MediaRepository>();
    await openAdaptationLink(context, link, mediaRepository);
  }

  bool _isSeen(AdaptationLink link) {
    final seen = Provider.of<SearchProvider?>(
      context,
      listen: false,
    )?.seenItems;
    if (seen == null) return false;
    return seen.any((s) => s.tmdbId == link.tmdbId && s.type == link.type);
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final remote = widget.remote;
    final advanced =
        Provider.of<SettingsProvider?>(context)?.advancedTracking ?? false;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (book != null)
            IconButton(
              key: const Key('bookMenuButton'),
              tooltip: context.l10n.bookMoreActions,
              icon: const Icon(Icons.more_vert),
              onPressed: () => unawaited(_openMenu(book)),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: !_loaded && remote == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _Header(
                    title: book?.title ?? remote?.title ?? '',
                    authors: book?.authors ?? remote?.authors ?? const [],
                    authorIds:
                        book?.authorIds ?? remote?.authorKeys ?? const [],
                    coverUrl: book?.coverUrl ?? remote?.coverUrl,
                    year: book?.firstPublishYear ?? remote?.publishYear,
                    pageCount: book?.pageCount ?? remote?.pageCount,
                    seriesName: book?.seriesName,
                    seriesPosition: book?.seriesPosition,
                  ),
                  const SizedBox(height: 20),
                  if (book != null) ...[
                    AppSegmented<BookStatus>(
                      segments: [
                        for (final s in BookStatus.values)
                          AppSegment(value: s, label: _statusLabel(s)),
                      ],
                      selected: book.status,
                      accent: context.appColors.book,
                      onChanged: (s) => unawaited(_setStatus(s)),
                    ),
                    const SizedBox(height: 20),
                    _Progress(
                      book: book,
                      controller: _pageController,
                      focusNode: _pageFocus,
                      onStep: _stepPage,
                      onSubmit: _submitPage,
                    ),
                    if (book.reads.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _Reads(
                        book: book,
                        advanced: advanced,
                        formatDate: _formatDate,
                        onReadAgain: () => unawaited(_readAgain()),
                        onEdit: (read) => unawaited(_editRead(book, read)),
                        onDelete: (read) => unawaited(
                          _deleteRead(read, title: context.l10n.bookDeleteRead),
                        ),
                      ),
                    ],
                    if (_adaptationRepository != null) ...[
                      const SizedBox(height: 24),
                      _Adaptations(
                        links: _adaptations,
                        loading: _adaptationsLoading,
                        loaded: _adaptationsLoaded,
                        onAdd: () => unawaited(_addAdaptation()),
                        onRemove: (link) => unawaited(_removeAdaptation(link)),
                        onOpen: (link) => unawaited(_openAdaptation(link)),
                        isSeen: _isSeen,
                      ),
                    ],
                    if (_mixedSaga != null) ...[
                      const SizedBox(height: 24),
                      MixedSagaSection(
                        name: _mixedSaga!.name,
                        books: _mixedSaga!.books,
                        films: _mixedSaga!.films,
                        booksFirst: true,
                        currentBookId: book.id,
                        onOpenBook: (b) => unawaited(
                          BookDetailPage.showLibraryBook(context, b),
                        ),
                        onOpenFilm: (item) =>
                            unawaited(MediaDetailPage.show(context, item)),
                      ),
                    ],
                  ] else if (_loaded && remote != null)
                    _AddButton(
                      onAdd: () => unawaited(_add(BookStatus.toRead)),
                      onMore: () => unawaited(_chooseAddStatus()),
                    ),
                ],
              ),
      ),
    );
  }
}

enum _MenuAction { editSeries, editPageCount, deleteLastRead, remove }

/// Page count input of the edit dialog. Owns its controller so that it is
/// disposed with the dialog route, after the closing animation.
class _PageCountField extends StatefulWidget {
  const _PageCountField({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_PageCountField> createState() => _PageCountFieldState();
}

class _PageCountFieldState extends State<_PageCountField> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('bookPageCountField'),
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: widget.onChanged,
    );
  }
}

/// Series fields of the « Edit series » dialog: the cycle name with
/// autocompletion over the cycles already present in the library, and the
/// optional decimal volume number.
class _SeriesField extends StatefulWidget {
  const _SeriesField({
    required this.initialName,
    required this.initialPosition,
    required this.cycles,
    required this.onNameChanged,
    required this.onPositionChanged,
  });

  final String initialName;
  final String initialPosition;
  final List<String> cycles;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onPositionChanged;

  @override
  State<_SeriesField> createState() => _SeriesFieldState();
}

class _SeriesFieldState extends State<_SeriesField> {
  late final _nameController = TextEditingController(text: widget.initialName);
  late final _nameFocusNode = FocusNode();
  late final _positionController = TextEditingController(
    text: widget.initialPosition,
  );

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    _positionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RawAutocomplete<String>(
          textEditingController: _nameController,
          focusNode: _nameFocusNode,
          optionsBuilder: (TextEditingValue value) {
            final text = value.text.trim().toLowerCase();
            if (text.isEmpty) return const Iterable<String>.empty();
            return widget.cycles.where((c) => c.toLowerCase().contains(text));
          },
          onSelected: (option) {
            _nameController.text = option;
            _nameController.selection = TextSelection.collapsed(
              offset: option.length,
            );
            widget.onNameChanged(option);
          },
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final option in options)
                      ListTile(
                        dense: true,
                        title: Text(option),
                        onTap: () => onSelected(option),
                      ),
                  ],
                ),
              ),
            ),
          ),
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            return TextField(
              key: const Key('bookSeriesNameField'),
              controller: controller,
              focusNode: focusNode,
              autofocus: true,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l10n.bookSeriesName),
              onChanged: widget.onNameChanged,
            );
          },
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('bookSeriesPositionField'),
          controller: _positionController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
          ],
          decoration: InputDecoration(labelText: l10n.bookSeriesPosition),
          onChanged: widget.onPositionChanged,
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.authors,
    required this.authorIds,
    required this.coverUrl,
    required this.year,
    required this.pageCount,
    required this.seriesName,
    required this.seriesPosition,
  });

  final String title;
  final List<String> authors;
  final List<String> authorIds;
  final String? coverUrl;
  final int? year;
  final int? pageCount;
  final String? seriesName;
  final double? seriesPosition;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final pages = pageCount;
    final meta = [
      if (year != null) '$year',
      if (pages != null) l10n.bookPageCount(pages),
    ].join(' · ');
    final seriesName = this.seriesName?.trim();
    final seriesLabel = (seriesName == null || seriesName.isEmpty)
        ? null
        : seriesPosition == null
        ? seriesName
        : l10n.bookSeriesChip(
            seriesName,
            SeriesName.formatPosition(seriesPosition!),
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookCover(title: title, coverUrl: coverUrl),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TypeChip(kind: MediaKind.book, extra: seriesLabel),
              const SizedBox(height: 8),
              Text(title, style: theme.textTheme.titleLarge),
              if (authors.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    for (var i = 0; i < authors.length; i++)
                      _AuthorName(
                        name: authors[i],
                        authorKey:
                            i < authorIds.length && authorIds[i].isNotEmpty
                            ? authorIds[i]
                            : null,
                      ),
                  ],
                ),
              ],
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  meta,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.appColors.text2,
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

/// Author name of the header; opens the author page when its Open Library
/// key is known.
class _AuthorName extends StatelessWidget {
  const _AuthorName({required this.name, this.authorKey});

  final String name;
  final String? authorKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = authorKey;
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: key == null ? context.appColors.text2 : theme.colorScheme.primary,
      decoration: key == null ? null : TextDecoration.underline,
    );
    if (key == null) return Text(name, style: style);
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => AuthorPage.show(context, authorKey: key, name: name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(name, style: style),
      ),
    );
  }
}

/// Adaptations section of the book page: linked films/series and the action
/// to link another one.
class _Adaptations extends StatelessWidget {
  const _Adaptations({
    required this.links,
    required this.loading,
    required this.loaded,
    required this.onAdd,
    required this.onRemove,
    required this.onOpen,
    required this.isSeen,
  });

  final List<AdaptationLink> links;
  final bool loading;
  final bool loaded;
  final VoidCallback onAdd;
  final ValueChanged<AdaptationLink> onRemove;
  final ValueChanged<AdaptationLink> onOpen;
  final bool Function(AdaptationLink link) isSeen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.bookAdaptationsTitle,
          onAction: onAdd,
          actionLabel: l10n.bookAdaptationAdd,
        ),
        if (loading && links.isEmpty)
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
        else if (links.isEmpty && loaded)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l10n.bookAdaptationEmpty,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.appColors.text2,
              ),
            ),
          )
        else
          AdaptationList(
            links: links,
            onOpen: onOpen,
            onRemove: onRemove,
            isSeen: isSeen,
          ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.book,
    required this.controller,
    required this.focusNode,
    required this.onStep,
    required this.onSubmit,
  });

  final LibraryBook book;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<int> onStep;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final total = book.pageCount;
    final progress = book.progress;
    final pageText = total == null
        ? l10n.bookPageOnly(book.currentPage)
        : l10n.bookPageOf(book.currentPage, total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                pageText,
                key: const Key('bookPageText'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (progress != null)
              Text(
                l10n.bookPercent((progress * 100).round()),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.appColors.text2,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (progress != null)
          MediaProgressBar(
            value: progress,
            kind: MediaKind.book,
            semanticLabel: pageText,
          )
        else
          Text(
            l10n.bookPageCountUnknown,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.appColors.text2,
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            _StepButton(
              label: '−10',
              semanticLabel: l10n.bookPagesBack(10),
              onTap: () => onStep(-10),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('bookPageField'),
                controller: controller,
                focusNode: focusNode,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.bookCurrentPageLabel,
                  isDense: true,
                ),
                onSubmitted: onSubmit,
              ),
            ),
            const SizedBox(width: 8),
            _StepButton(
              label: '+10',
              semanticLabel: l10n.bookPagesForward(10),
              onTap: () => onStep(10),
            ),
            const SizedBox(width: 8),
            _StepButton(
              label: '+50',
              semanticLabel: l10n.bookPagesForward(50),
              onTap: () => onStep(50),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AppTapTarget(
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: Container(
        width: kMinTapTarget,
        height: kMinTapTarget,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
        ),
        child: ExcludeSemantics(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// Finished reads: one summary line in simple mode, the editable list
/// « Lectures » in advanced mode; both end with « Relu ».
class _Reads extends StatelessWidget {
  const _Reads({
    required this.book,
    required this.advanced,
    required this.formatDate,
    required this.onReadAgain,
    required this.onEdit,
    required this.onDelete,
  });

  final LibraryBook book;
  final bool advanced;
  final String Function(DateTime) formatDate;
  final VoidCallback onReadAgain;
  final ValueChanged<BookRead> onEdit;
  final ValueChanged<BookRead> onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.appColors;
    final readAgain = OutlinedButton.icon(
      key: const Key('bookReadAgainButton'),
      onPressed: onReadAgain,
      icon: const Icon(Icons.add, size: 18),
      label: Text(l10n.bookReadAgain),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, kMinTapTarget),
      ),
    );
    if (advanced) {
      return Column(
        key: const Key('bookReadsSection'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.bookReadsSectionTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (var i = 0; i < book.reads.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.history, color: colors.book),
              title: Text(
                '${l10n.bookReadOrdinal('${i + 1}')} · '
                '${formatDate(book.reads[i].finishedAt)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: l10n.seenEditViewing,
                    onPressed: () => onEdit(book.reads[i]),
                  ),
                  IconButton(
                    icon: Icon(Icons.delete_outline, color: colors.danger),
                    tooltip: l10n.bookDeleteRead,
                    onPressed: () => onDelete(book.reads[i]),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          readAgain,
        ],
      );
    }
    final last = formatDate(book.lastFinishedAt!);
    final summary = book.readCount > 1
        ? l10n.bookReadTimes(book.readCount, last)
        : l10n.bookReadOnce(last);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.check, size: 16, color: colors.success),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                summary,
                key: const Key('bookReadsSummary'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        readAgain,
      ],
    );
  }
}

/// « + À lire | ▾ »: adds to « À lire », the arrow offers the other statuses.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onAdd, required this.onMore});

  final VoidCallback onAdd;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: const Key('bookAddButton'),
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(l10n.bookAddToRead),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, kMinTapTarget),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(24),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        FilledButton(
          key: const Key('bookAddMoreButton'),
          onPressed: onMore,
          style: FilledButton.styleFrom(
            minimumSize: const Size(kMinTapTarget, kMinTapTarget),
            padding: EdgeInsets.zero,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
            ),
          ),
          child: Semantics(
            label: l10n.bookAddOptions,
            child: const Icon(Icons.arrow_drop_down),
          ),
        ),
      ],
    );
  }
}
