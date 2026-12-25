import 'package:flutter/material.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/section_header.dart';
import 'package:mediavore/features/books/domain/entities/book_sources.dart';
import 'package:mediavore/features/books/domain/entities/book_status.dart';
import 'package:mediavore/features/books/presentation/providers/book_library_provider.dart';
import 'package:mediavore/features/library/presentation/widgets/list_dialogs.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/together/presentation/pages/together_results_page.dart';
import 'package:mediavore/features/together/presentation/providers/together_session_provider.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Screen to configure and run a Together session by exchanging list QR codes.
class TogetherPage extends StatefulWidget {
  const TogetherPage({super.key, this.scannerBuilder});

  /// Allows tests to mock the QR scanner without camera access.
  final ListScannerBuilder? scannerBuilder;

  @override
  State<TogetherPage> createState() => _TogetherPageState();
}

class _TogetherPageState extends State<TogetherPage> {
  int _currentQrIndex = 0;

  Future<void> _scanFriendQr() async {
    final l10n = context.l10n;
    final session = context.read<TogetherSessionProvider>();

    final code = await showListScanner(
      context,
      scannerBuilder: widget.scannerBuilder,
    );
    if (code == null) return;

    final payload = ListShareCodec.parse(code);
    if (payload == null) {
      showAppMessage(l10n.listsInvalidLink);
      return;
    }

    final sharedName = payload.name.trim();
    session.addParticipantChunk(
      name: sharedName.isEmpty ? l10n.togetherFriendName : sharedName,
      part: payload.part,
      totalParts: payload.totalParts,
      entries: payload.entries,
      bookWorkIds: payload.bookWorkIds,
      reservedNames: {l10n.togetherYouHost},
    );

    if (payload.totalParts > 1 && payload.part < payload.totalParts) {
      showAppMessage(
        l10n.togetherScanNextPart(payload.part + 1, payload.totalParts),
      );
    }
  }

  void _confirmResetSession() {
    final l10n = context.l10n;
    final session = context.read<TogetherSessionProvider>();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.togetherResetSession),
        content: Text(l10n.togetherResetConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              session.reset();
              setState(() => _currentQrIndex = 0);
            },
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
  }

  /// Tile of a scanned friend. A « Un livre » participant's QR carries only
  /// work ids (its [TogetherParticipant.entries] stay empty), so the count
  /// comes from the list actually shared.
  Widget _buildFriendTile({
    required TogetherSessionProvider session,
    required TogetherParticipant participant,
  }) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final itemCount = session.isBookSession
        ? participant.bookWorkIds.length
        : participant.entries.length;
    return ListTile(
      key: Key('together_participant_${participant.name}'),
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: colors.duo,
        child: Text(
          participant.initials,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: contrastingForeground(colors.duo),
          ),
        ),
      ),
      title: Text(
        participant.name,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        participant.isComplete
            ? l10n.togetherItemsCount(itemCount)
            : '${l10n.togetherItemsCount(itemCount)} • ${l10n.togetherMultiQrPart(participant.scannedParts.length, participant.totalParts)}',
      ),
      trailing: IconButton(
        icon: Icon(Icons.remove_circle_outline, color: colors.danger),
        tooltip: l10n.commonDelete,
        onPressed: () => session.removeParticipant(participant.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final theme = Theme.of(context);
    final searchProvider = context.watch<SearchProvider>();
    final bookLibrary = context.watch<BookLibraryProvider>();
    final session = context.watch<TogetherSessionProvider>();

    final hostListEntries = ListShareCodec.parseEntries(
      searchProvider.listEntries[session.selectedListName] ?? const [],
    );

    // Manual media (negative per-device ids) are local-only and never shared:
    // the QR encodes only the shareable entries and the host counter counts
    // them too, with a warning below the host tile when some are dropped.
    final shareableHostEntries = hostListEntries
        .where(ListShareCodec.isShareable)
        .toList();
    final hostManualCount = ListShareCodec.countUnshareable(hostListEntries);

    // « Un livre » sessions share the host's « À lire » books by Open Library
    // work id; books without a work id cannot be matched across phones and
    // are skipped.
    final hostBookWorkIds = session.isBookSession
        ? bookLibrary
              .ofStatus(BookStatus.toRead)
              .map(BookSources.workIdOf)
              .whereType<String>()
              .toList()
        : const <String>[];

    // A book session shares only the « À lire » work ids: the host's
    // watchlist and other lists are irrelevant to « Un livre ».
    final hostUrls = ListShareCodec.createTogetherUrls(
      entries: session.isBookSession ? const [] : shareableHostEntries,
      bookWorkIds: hostBookWorkIds,
    );

    if (_currentQrIndex >= hostUrls.length) {
      _currentQrIndex = 0;
    }

    final availableLists = <String>{
      'watchlist',
      ...searchProvider.listNames,
    }.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.togetherSessionSetup),
        actions: [
          if (session.hasSession)
            IconButton(
              key: const Key('together_reset_button'),
              icon: const Icon(Icons.refresh),
              tooltip: l10n.togetherResetSession,
              onPressed: _confirmResetSession,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // 1. "On choisit" segmented control
          Text(
            l10n.togetherWeAreChoosing,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<TogetherSessionType>(
            key: const Key('together_type_segmented_button'),
            segments: [
              ButtonSegment<TogetherSessionType>(
                value: TogetherSessionType.any,
                label: Text(l10n.togetherChoiceAny),
              ),
              ButtonSegment<TogetherSessionType>(
                value: TogetherSessionType.movie,
                label: Text(l10n.togetherChoiceMovie),
              ),
              ButtonSegment<TogetherSessionType>(
                value: TogetherSessionType.tv,
                label: Text(l10n.togetherChoiceTv),
              ),
              ButtonSegment<TogetherSessionType>(
                value: TogetherSessionType.book,
                label: Text(l10n.togetherChoiceBook),
              ),
            ],
            selected: {session.sessionType},
            onSelectionChanged: (selection) {
              session.setSessionType(selection.first);
              setState(() => _currentQrIndex = 0);
            },
          ),
          const SizedBox(height: 16),

          // 2. "Ma liste" dropdown selector, or the fixed « À lire » list for
          // book sessions (no list picker: a book session is always about the
          // host's « À lire » books).
          if (session.isBookSession)
            Row(
              children: [
                Text(
                  l10n.togetherMyListLabel,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.bookStatusToRead,
                    style: theme.textTheme.bodyLarge,
                    key: const Key('together_fixed_list_label'),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Text(
                  l10n.togetherMyListLabel,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<String>(
                    key: const Key('together_list_dropdown'),
                    value: availableLists.contains(session.selectedListName)
                        ? session.selectedListName
                        : 'watchlist',
                    isExpanded: true,
                    items: availableLists.map((name) {
                      final displayName = name == 'watchlist'
                          ? l10n.listsWatchlist
                          : name;
                      return DropdownMenuItem<String>(
                        value: name,
                        child: Text(displayName),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        session.setSelectedListName(value);
                        setState(() => _currentQrIndex = 0);
                      }
                    },
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),

          // 3. Host QR code card
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  QrImageView(
                    key: const Key('together_qr_image'),
                    data: hostUrls[_currentQrIndex],
                    size: 200.0,
                    backgroundColor: Colors.white,
                  ),
                  if (hostUrls.length > 1) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.chevron_left,
                            color: Colors.black,
                          ),
                          onPressed: _currentQrIndex > 0
                              ? () => setState(() => _currentQrIndex--)
                              : null,
                        ),
                        Text(
                          l10n.togetherMultiQrPart(
                            _currentQrIndex + 1,
                            hostUrls.length,
                          ),
                          style: const TextStyle(
                            color: Colors.black87,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.chevron_right,
                            color: Colors.black,
                          ),
                          onPressed: _currentQrIndex < hostUrls.length - 1
                              ? () => setState(() => _currentQrIndex++)
                              : null,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. Warning notice
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline, size: 20, color: colors.text2),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.togetherWarningNotice,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.text2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 5. Scan a friend's QR button
          ElevatedButton.icon(
            key: const Key('together_scan_button'),
            onPressed: _scanFriendQr,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l10n.togetherScanQrButton),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: colors.primary,
              foregroundColor: contrastingForeground(colors.primary),
            ),
          ),
          const SizedBox(height: 24),

          // 6. Participants list
          SectionHeader(
            title:
                '${l10n.togetherParticipantsTitle} (${session.participants.length + 1})',
          ),
          const SizedBox(height: 8),

          // Host participant entry
          ListTile(
            key: const Key('together_participant_host'),
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: colors.primary,
              child: Text(
                l10n.togetherHostInitials,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: contrastingForeground(colors.primary),
                ),
              ),
            ),
            title: Text(
              l10n.togetherYouHost,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              l10n.togetherItemsCount(
                session.isBookSession
                    ? hostBookWorkIds.length
                    : shareableHostEntries.length,
              ),
            ),
          ),
          // Manual media are local-only: warn that they are not shared.
          if (!session.isBookSession && hostManualCount > 0)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 8),
              child: Text(
                l10n.manualMediaNotShared(hostManualCount),
                key: const Key('together_manual_not_shared'),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.text2),
              ),
            ),

          // Scanned friends entries
          for (final participant in session.participants)
            _buildFriendTile(session: session, participant: participant),

          const SizedBox(height: 16),

          // 7. Prompt text if no friends scanned
          if (session.participants.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Center(
                child: Text(
                  l10n.togetherScanPrompt,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.text2,
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),

          const SizedBox(height: 8),

          // 8. "Voir les titres en commun" button
          ElevatedButton(
            key: const Key('together_see_common_button'),
            onPressed: session.participants.isEmpty
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const TogetherResultsPage(),
                      ),
                    );
                  },
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: colors.success,
              foregroundColor: contrastingForeground(colors.success),
            ),
            child: Text(
              l10n.togetherSeeCommonTitles,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
