import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/domain/entities/manual_media.dart';
import 'package:mediavore/core/error/exceptions.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/formatters.dart';
import 'package:mediavore/core/utils/manual_poster_store.dart';
import 'package:mediavore/core/utils/poster_image_provider.dart';
import 'package:mediavore/core/utils/tmdb_image_utils.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/media_details/data/datasources/episode_links_resolver.dart';
import 'package:mediavore/features/media_details/data/datasources/video_link_resolver.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

/// General page for adding or editing a manual media item absent from TMDB.
class ManualMediaFormPage extends StatefulWidget {
  const ManualMediaFormPage({
    super.key,
    this.initialMedia,
    this.initialTitle,
    this.onPickImage,
    this.linkResolver,
  });

  final ManualMedia? initialMedia;
  final String? initialTitle;

  /// Optional override for picking an image path (used in widget tests).
  final Future<String?> Function()? onPickImage;

  /// Optional override for resolving video links (used in widget tests).
  final VideoLinkResolver? linkResolver;

  @visibleForTesting
  static const Key titleFieldKey = Key('manual_media_title_field');
  @visibleForTesting
  static const Key runtimeFieldKey = Key('manual_media_runtime_field');
  @visibleForTesting
  static const Key sourceUrlFieldKey = Key('manual_media_source_url_field');
  @visibleForTesting
  static const Key saveButtonKey = Key('manual_media_save_button');
  @visibleForTesting
  static const Key addSeasonButtonKey = Key('manual_media_add_season_button');
  @visibleForTesting
  static const Key fillFromZoneKey = Key('manual_media_fill_from_zone');
  @visibleForTesting
  static const Key fillUrlFieldKey = Key('manual_media_fill_url_field');
  @visibleForTesting
  static const Key fillButtonKey = Key('manual_media_fill_button');
  @visibleForTesting
  static const Key episodeLinksFieldKey = Key(
    'manual_media_episode_links_field',
  );
  @visibleForTesting
  static const Key episodeLinksAddButtonKey = Key(
    'manual_media_episode_links_add_button',
  );

  @override
  State<ManualMediaFormPage> createState() => _ManualMediaFormPageState();
}

class _ManualMediaFormPageState extends State<ManualMediaFormPage> {
  final _formKey = GlobalKey<FormState>();
  late ManualMediaKind _kind;
  late final TextEditingController _titleController;
  late final TextEditingController _originalTitleController;
  late final TextEditingController _overviewController;
  late final TextEditingController _releaseDateController;
  late final TextEditingController _runtimeController;
  late final TextEditingController _posterUrlController;
  late final TextEditingController _genresController;
  late final TextEditingController _countriesController;
  late final TextEditingController _sourceUrlController;
  final _fillUrlController = TextEditingController();
  final List<TextEditingController> _seasonControllers = [];
  final _episodeLinksController = TextEditingController();

  /// Episodes of the video series being edited (numbers are 1-based and
  /// renumbered after every mutation).
  final List<ManualEpisode> _episodes = [];
  bool _isResolvingEpisodes = false;
  int _resolvedProgress = 0;
  int _resolvedTotal = 0;
  String? _localPosterPath;

  /// Images copied into `manual_posters/` by this form, deleted unless saved.
  final List<String> _createdPosters = [];
  bool _saved = false;
  String? _savedPosterPath;
  bool _isSaving = false;
  bool _isFilling = false;

  /// Provider detected from the last filled link ("youtube", "vimeo", …).
  String? _sourceProvider;

  bool get _isEditing => widget.initialMedia != null;

  @override
  void initState() {
    super.initState();
    final m = widget.initialMedia;
    _kind = m?.kind ?? ManualMediaKind.movie;
    _titleController = TextEditingController(
      text: m?.title ?? widget.initialTitle ?? '',
    );
    _originalTitleController = TextEditingController(
      text: m?.originalTitle ?? '',
    );
    _overviewController = TextEditingController(text: m?.overview ?? '');
    _releaseDateController = TextEditingController(text: m?.releaseDate ?? '');
    _runtimeController = TextEditingController(
      text: m?.runtime != null ? '${m!.runtime}' : '',
    );
    final initialPoster = m?.posterPath;
    if (TmdbImageUtils.isLocalPath(initialPoster)) {
      _localPosterPath = initialPoster;
      _posterUrlController = TextEditingController();
    } else {
      _posterUrlController = TextEditingController(text: initialPoster ?? '');
    }
    _genresController = TextEditingController(
      text: m?.genres?.join(', ') ?? '',
    );
    _countriesController = TextEditingController(
      text: m?.originCountries?.join(', ') ?? '',
    );
    _sourceUrlController = TextEditingController(text: m?.sourceUrl ?? '');
    _sourceProvider = m?.sourceProvider;

    final initialSeasons = m?.seasons;
    if (initialSeasons != null && initialSeasons.isNotEmpty) {
      for (final count in initialSeasons) {
        _seasonControllers.add(TextEditingController(text: '$count'));
      }
    } else {
      _seasonControllers.add(TextEditingController(text: '10'));
    }
    _episodes.addAll(m?.episodes ?? const []);
    _renumberEpisodes();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _originalTitleController.dispose();
    _overviewController.dispose();
    _releaseDateController.dispose();
    _runtimeController.dispose();
    _posterUrlController.dispose();
    _genresController.dispose();
    _countriesController.dispose();
    _sourceUrlController.dispose();
    _fillUrlController.dispose();
    _episodeLinksController.dispose();
    for (final c in _seasonControllers) {
      c.dispose();
    }
    // Images picked but not saved (form cancelled, or replaced before saving).
    final kept = _saved ? _savedPosterPath : null;
    for (final path in _createdPosters) {
      if (path != kept) unawaited(ManualPosterStore.deleteIfManaged(path));
    }
    super.dispose();
  }

  String? _trimmedOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  List<String>? _splitCommaList(TextEditingController controller) {
    final items = controller.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return items.isEmpty ? null : items;
  }

  Future<void> _pickImage() async {
    String? pickedPath;
    if (widget.onPickImage != null) {
      pickedPath = await widget.onPickImage!();
    } else {
      final result = await FilePicker.pickFiles(type: FileType.image);
      pickedPath = result.firstOrNull?.path;
    }
    if (pickedPath == null || !mounted) return;

    try {
      pickedPath = await ManualPosterStore.importPicked(pickedPath);
      _createdPosters.add(pickedPath);
    } catch (e) {
      // Fallback to the original path if copying fails (e.g. in widget tests).
      debugPrint('ManualMediaFormPage: could not copy picked image: $e');
    }

    if (!mounted) return;
    setState(() {
      _localPosterPath = pickedPath;
      _posterUrlController.clear();
    });
  }

  void _clearImage() {
    setState(() {
      _localPosterPath = null;
      _posterUrlController.clear();
    });
  }

  void _addSeason() {
    setState(() {
      _seasonControllers.add(TextEditingController(text: '10'));
    });
  }

  void _removeSeason(int index) {
    if (_seasonControllers.length <= 1) return;
    setState(() {
      final removed = _seasonControllers.removeAt(index);
      removed.dispose();
    });
  }

  /// Re-numbers [episodes] to 1-based consecutive order after a mutation.
  void _renumberEpisodes() {
    for (var i = 0; i < _episodes.length; i++) {
      if (_episodes[i].episodeNumber == i + 1) continue;
      _episodes[i] = _episodes[i].copyWith(episodeNumber: i + 1);
    }
  }

  void _removeEpisode(int index) {
    setState(() {
      _episodes.removeAt(index);
      _renumberEpisodes();
    });
  }

  /// Pastes every link of the field as episodes appended at the end of the
  /// list (in pasted order, numbered consecutively).
  Future<void> _addEpisodesFromLinks() async {
    final lines = _episodeLinksController.text
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    final l10n = context.l10n;
    if (lines.length > maxEpisodeLinksPerPaste) {
      showAppMessage(
        l10n.manualMediaEpisodeLinksTooMany(maxEpisodeLinksPerPaste),
      );
    }
    setState(() {
      _isResolvingEpisodes = true;
      _resolvedProgress = 0;
      _resolvedTotal = 0;
    });
    try {
      final results = await resolveEpisodeLinks(
        _linkResolver,
        lines,
        existingUrls: [
          for (final e in _episodes)
            if (e.sourceUrl != null) e.sourceUrl!,
        ],
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _resolvedProgress = done;
            _resolvedTotal = total;
          });
        },
      );
      if (!mounted) return;

      // Prefill the series fields only when they are still empty, never
      // overwriting what the user already filled.
      final first = results.where((r) => r.hasMetadata).firstOrNull;
      if (first != null) {
        if (_titleController.text.trim().isEmpty) {
          final title = first.author ?? first.title;
          if (title != null) _titleController.text = title;
        }
        if (_localPosterPath == null &&
            _posterUrlController.text.trim().isEmpty) {
          final thumbnail = results
              .map((r) => r.thumbnailUrl)
              .whereType<String>()
              .firstOrNull;
          if (thumbnail != null) _posterUrlController.text = thumbnail;
        }
        if (_releaseDateController.text.trim().isEmpty) {
          final dates =
              results.map((r) => r.releaseDate).whereType<String>().toList()
                ..sort();
          if (dates.isNotEmpty) _releaseDateController.text = dates.first;
        }
        final providers = results
            .map((r) => r.sourceProvider)
            .whereType<VideoLinkProvider>()
            .toSet();
        if (_sourceProvider == null && providers.length == 1) {
          _sourceProvider = providers.first.name;
        }
      }

      setState(() {
        final start = _episodes.length;
        _episodes.addAll([
          for (var i = 0; i < results.length; i++)
            ManualEpisode(
              episodeNumber: start + i + 1,
              title: results[i].title,
              sourceUrl: results[i].sourceUrl,
              runtime: results[i].runtime,
              releaseDate: results[i].releaseDate,
              thumbnailUrl: results[i].thumbnailUrl,
            ),
        ]);
        _episodeLinksController.clear();
      });
      final withoutInformation = results.where((r) => !r.hasMetadata).length;
      showAppMessage(
        withoutInformation == 0
            ? l10n.manualMediaEpisodeLinksAdded(results.length)
            : l10n.manualMediaEpisodeLinksAddedPartial(
                results.length,
                withoutInformation,
              ),
      );
    } catch (e) {
      debugPrint('ManualMediaFormPage: add episodes failed: $e');
      if (mounted) showAppMessage(l10n.manualMediaEpisodeLinksError);
    } finally {
      if (mounted) setState(() => _isResolvingEpisodes = false);
    }
  }

  /// "E1 · title-or-link · duration" row for one episode of the list.
  String _episodeRowLabel(ManualEpisode episode) {
    final label = episode.title ?? episode.sourceUrl ?? '';
    var text = 'E${episode.episodeNumber} · $label';
    final duration = Formatters.formatEpisodeDuration(episode.runtime);
    if (duration.isNotEmpty) text = '$text · $duration';
    return text;
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      final provider = context.read<SearchProvider>();
      final runtimeText = _trimmedOrNull(_runtimeController);
      final runtime = runtimeText == null ? null : int.tryParse(runtimeText);
      // A video series built from links always has exactly one season holding
      // every episode (invariant enforced in this single place on save).
      final episodes =
          _kind == ManualMediaKind.videoSeries && _episodes.isNotEmpty
          ? _episodes
          : null;
      final seasons = episodes != null
          ? [episodes.length]
          : _kind.isSeries
          ? [
              for (final c in _seasonControllers)
                int.tryParse(c.text.trim()) ?? 1,
            ]
          : null;
      final posterPath =
          _localPosterPath ?? _trimmedOrNull(_posterUrlController);

      final ManualMedia saved;
      if (_isEditing) {
        final existing = widget.initialMedia!;
        saved = await provider.updateManualMedia(
          existing.copyWith(
            kind: _kind,
            title: _titleController.text.trim(),
            originalTitle: () => _trimmedOrNull(_originalTitleController),
            overview: () => _trimmedOrNull(_overviewController),
            releaseDate: () => _trimmedOrNull(_releaseDateController),
            runtime: () => runtime,
            seasons: () => seasons,
            posterPath: () => posterPath,
            genres: () => _splitCommaList(_genresController),
            originCountries: () => _splitCommaList(_countriesController),
            sourceUrl: () => _trimmedOrNull(_sourceUrlController),
            sourceProvider: () => _sourceProvider,
            episodes: () => episodes,
          ),
        );
      } else {
        saved = await provider.createManualMedia(
          kind: _kind,
          title: _titleController.text.trim(),
          originalTitle: _trimmedOrNull(_originalTitleController),
          overview: _trimmedOrNull(_overviewController),
          releaseDate: _trimmedOrNull(_releaseDateController),
          runtime: runtime,
          seasons: seasons,
          posterPath: posterPath,
          genres: _splitCommaList(_genresController),
          originCountries: _splitCommaList(_countriesController),
          sourceUrl: _trimmedOrNull(_sourceUrlController),
          sourceProvider: _sourceProvider,
          episodes: episodes,
        );
      }

      _saved = true;
      _savedPosterPath = saved.posterPath;
      final previousPoster = widget.initialMedia?.posterPath;
      if (previousPoster != saved.posterPath) {
        unawaited(ManualPosterStore.deleteIfManaged(previousPoster));
      }
      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (e) {
      debugPrint('ManualMediaFormPage: save failed: $e');
      if (mounted) showAppMessage(context.l10n.manualMediaSaveError);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  VideoLinkResolver get _linkResolver =>
      widget.linkResolver ?? locator<VideoLinkResolver>();

  Future<void> _fillFromLink() async {
    final link = _fillUrlController.text.trim();
    if (link.isEmpty) return;
    setState(() => _isFilling = true);
    try {
      final draft = await _linkResolver.resolve(link);
      if (!mounted) return;
      final provider = context.read<SearchProvider>();
      final normalized = VideoLinkResolver.normalizeVideoUrl(link);
      // Exclude the item being edited: filling from its own link is a refresh,
      // not a duplicate.
      final currentId = widget.initialMedia?.localId;
      final existing = (await provider.getAllManualMedia()).where(
        (m) =>
            m.localId != currentId &&
            m.sourceUrl != null &&
            VideoLinkResolver.normalizeVideoUrl(m.sourceUrl!) == normalized,
      );
      if (!mounted) return;
      if (existing.isNotEmpty) {
        await _askOverwriteDuplicate(existing.first, draft);
        return;
      }
      _applyDraft(draft);
    } on VideoLinkException catch (e) {
      if (!mounted) return;
      showAppMessage(_fillErrorText(context.l10n, e.reason));
    } catch (e) {
      debugPrint('ManualMediaFormPage: fill failed: $e');
      if (!mounted) return;
      showAppMessage(context.l10n.manualMediaFillErrorNoMetadata);
    } finally {
      if (mounted) setState(() => _isFilling = false);
    }
  }

  /// Resolver failure message for [reason].
  String _fillErrorText(AppLocalizations l10n, VideoLinkFailure reason) =>
      switch (reason) {
        VideoLinkFailure.invalidUrl => l10n.manualMediaFillErrorInvalid,
        VideoLinkFailure.notFound => l10n.manualMediaFillErrorNotFound,
        VideoLinkFailure.network => l10n.manualMediaFillErrorNetwork,
        VideoLinkFailure.noMetadata => l10n.manualMediaFillErrorNoMetadata,
      };

  /// Overwrites the empty fields with [draft] and remembers its provider.
  /// The normalized source link always wins: it is the key of the item.
  void _applyDraft(VideoLinkDraft draft) {
    setState(() {
      if (_titleController.text.trim().isEmpty && draft.title != null) {
        _titleController.text = draft.title!;
      }
      if (_releaseDateController.text.trim().isEmpty &&
          draft.releaseDate != null) {
        _releaseDateController.text = draft.releaseDate!;
      }
      if (_runtimeController.text.trim().isEmpty &&
          draft.durationMinutes != null) {
        _runtimeController.text = '${draft.durationMinutes}';
      }
      final hasLocalPoster = _localPosterPath != null;
      if (!hasLocalPoster &&
          _posterUrlController.text.trim().isEmpty &&
          draft.thumbnailUrl != null) {
        _posterUrlController.text = draft.thumbnailUrl!;
      }
      if (_overviewController.text.trim().isEmpty &&
          draft.description != null) {
        _overviewController.text = draft.description!;
      }
      _sourceUrlController.text = draft.sourceUrl;
      _sourceProvider = draft.sourceProvider.name;
    });
    showAppMessage(context.l10n.manualMediaFillDone);
  }

  /// Asks what to do when [existing] already holds the normalized link: open
  /// its detail page or fill the fields anyway.
  Future<void> _askOverwriteDuplicate(
    ManualMedia existing,
    VideoLinkDraft draft,
  ) async {
    final l10n = context.l10n;
    final choice = await showAppDialog<String>(
      context: context,
      title: l10n.manualMediaDuplicateTitle,
      message: l10n.manualMediaDuplicateMessage(existing.title),
      actions: [
        AppDialogAction(label: l10n.manualMediaDuplicateOpen, value: 'open'),
        AppDialogAction(label: l10n.manualMediaDuplicateFill, value: 'fill'),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'open') {
      final navigator = Navigator.of(context);
      navigator.pop();
      unawaited(
        MediaDetailPage.show(navigator.context, existing.toMediaItem()),
      );
    } else {
      _applyDraft(draft);
    }
  }

  bool _isKindSelectable(ManualMediaKind kind) =>
      !_isEditing || kind.mediaType == widget.initialMedia!.kind.mediaType;

  String _kindLabel(AppLocalizations l10n, ManualMediaKind kind) =>
      switch (kind) {
        ManualMediaKind.movie => l10n.manualMediaKindMovie,
        ManualMediaKind.tv => l10n.manualMediaKindTv,
        ManualMediaKind.video => l10n.manualMediaKindVideo,
        ManualMediaKind.videoSeries => l10n.manualMediaKindVideoSeries,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final localImage = localPosterImageProvider(_localPosterPath);
    final urlText = _posterUrlController.text.trim();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? l10n.manualMediaEditTitle : l10n.manualMediaAddTitle,
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.manualMediaKindLabel,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final kind in ManualMediaKind.values)
                    ChoiceChip(
                      key: Key('manual_media_kind_${kind.name}'),
                      label: Text(_kindLabel(l10n, kind)),
                      selected: _kind == kind,
                      // History, lists and likes are keyed by (id, type):
                      // switching movie <-> series while editing would orphan
                      // them, so only same-type kinds stay selectable.
                      onSelected: _isKindSelectable(kind)
                          ? (_) => setState(() => _kind = kind)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              // Episodes from links: one episode per pasted link (#457).
              if (_kind == ManualMediaKind.videoSeries) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.manualMediaEpisodeLinksTitle,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.manualMediaEpisodeLinksHint,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.text2),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: ManualMediaFormPage.episodeLinksFieldKey,
                        controller: _episodeLinksController,
                        maxLines: 5,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          labelText: l10n.manualMediaEpisodeLinksLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.tonalIcon(
                          key: ManualMediaFormPage.episodeLinksAddButtonKey,
                          onPressed: _isResolvingEpisodes
                              ? null
                              : _addEpisodesFromLinks,
                          icon: _isResolvingEpisodes
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.playlist_add),
                          label: Text(l10n.manualMediaEpisodeLinksAdd),
                        ),
                      ),
                      if (_isResolvingEpisodes) ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 4),
                        Text(
                          l10n.manualMediaEpisodeLinksProgress(
                            _resolvedProgress,
                            _resolvedTotal,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (_episodes.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (var i = 0; i < _episodes.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _episodeRowLabel(_episodes[i]),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ),
                                IconButton(
                                  tooltip: l10n.manualMediaEpisodeRemove,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    size: 18,
                                  ),
                                  onPressed: () => _removeEpisode(i),
                                ),
                              ],
                            ),
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton.icon(
                            onPressed: () => setState(_episodes.clear),
                            icon: const Icon(Icons.delete_outline),
                            label: Text(l10n.manualMediaEpisodeRemoveAll),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // Fill helpers: prefill the fields from a video link (#455).
              if (_kind == ManualMediaKind.video) ...[
                Container(
                  key: ManualMediaFormPage.fillFromZoneKey,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.manualMediaFillTitle,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.manualMediaFillHint,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.text2),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: ManualMediaFormPage.fillUrlFieldKey,
                        controller: _fillUrlController,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          labelText: l10n.manualMediaFillUrlLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.tonalIcon(
                          key: ManualMediaFormPage.fillButtonKey,
                          onPressed: _isFilling ? null : _fillFromLink,
                          icon: _isFilling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.link),
                          label: Text(l10n.manualMediaFillButton),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                key: ManualMediaFormPage.titleFieldKey,
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaTitleLabel,
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? l10n.manualMediaTitleRequired
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _originalTitleController,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaOriginalTitleLabel,
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _releaseDateController,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaReleaseDateLabel,
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: ManualMediaFormPage.runtimeFieldKey,
                controller: _runtimeController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: _kind.isSeries
                      ? l10n.manualMediaEpisodeRuntimeLabel
                      : l10n.manualMediaRuntimeLabel,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final parsed = int.tryParse(v.trim());
                  if (parsed == null || parsed <= 0) {
                    return l10n.manualMediaInvalidNumber;
                  }
                  return null;
                },
              ),
              if (_kind.isSeries) ...[
                const SizedBox(height: 16),
                if (_kind == ManualMediaKind.videoSeries &&
                    _episodes.isNotEmpty)
                  Text(
                    l10n.manualMediaOneSeasonLine(_episodes.length),
                    style: Theme.of(context).textTheme.titleSmall,
                  )
                else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.manualMediaSeasonsSection,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      TextButton.icon(
                        key: ManualMediaFormPage.addSeasonButtonKey,
                        onPressed: _addSeason,
                        icon: const Icon(Icons.add),
                        label: Text(l10n.manualMediaAddSeason),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _seasonControllers.length; i++) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: Key('manual_media_season_${i + 1}_episodes'),
                            controller: _seasonControllers[i],
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText:
                                  '${l10n.manualMediaSeasonLabel(i + 1)} · ${l10n.manualMediaEpisodesLabel}',
                              border: const OutlineInputBorder(),
                            ),
                            validator: (v) {
                              final parsed = int.tryParse((v ?? '').trim());
                              if (parsed == null || parsed <= 0) {
                                return l10n.manualMediaInvalidNumber;
                              }
                              return null;
                            },
                          ),
                        ),
                        if (_seasonControllers.length > 1)
                          IconButton(
                            tooltip: l10n.manualMediaRemoveSeason,
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => _removeSeason(i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
              const SizedBox(height: 16),
              Text(
                l10n.manualMediaPosterSection,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l10n.manualMediaPickImage),
                  ),
                  if (localImage != null || urlText.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: l10n.manualMediaClearImage,
                      icon: const Icon(Icons.close),
                      onPressed: _clearImage,
                    ),
                  ],
                ],
              ),
              if (localImage != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image(
                      image: localImage,
                      width: 88,
                      height: 132,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextFormField(
                controller: _posterUrlController,
                enabled: _localPosterPath == null,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaPosterUrlLabel,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _overviewController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaOverviewLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _genresController,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaGenresLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _countriesController,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaCountriesLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: ManualMediaFormPage.sourceUrlFieldKey,
                controller: _sourceUrlController,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: l10n.manualMediaSourceUrlLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: ManualMediaFormPage.saveButtonKey,
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.manualMediaSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
