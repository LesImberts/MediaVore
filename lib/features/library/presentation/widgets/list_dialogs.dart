import 'package:flutter/material.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/code_scanner_sheet.dart';
import 'package:mediavore/core/widgets/prompt_field.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

/// A list received through a share link or a QR code.
@immutable
class SharedList {
  const SharedList({required this.name, required this.entries});

  final String name;

  /// Entries as `id:type`.
  final List<String> entries;
}

/// Builds the camera view of [showListScanner]; calls `onCode` with each
/// decoded value. Tests replace it, the camera being unavailable there.
typedef ListScannerBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onCode);

/// Whether [link] looks like a MediaVore share or together session link.
bool isSharedListLink(String link) =>
    link.startsWith('mediavore://share') ||
    link.startsWith('mediavore://together') ||
    link.startsWith('https://mediavore.app/share');

/// Reads the list carried by a share [link]; `null` when it has none.
SharedList? parseSharedListLink(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null) return null;
  final payload = ListShareCodec.decodeUri(uri);
  if (payload == null || payload.entries.isEmpty) return null;
  return SharedList(
    name: payload.name,
    entries: payload.entries.map((e) => e.toString()).toList(),
  );
}

/// Asks for a single line of text; completes with the trimmed text, or `null`
/// when the dialog is dismissed.
Future<String?> _promptText({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  String? message,
  String? label,
  String? hint,
  String initialText = '',
}) async {
  var text = initialText;
  final confirmed = await showAppDialog<bool>(
    context: context,
    title: title,
    message: message,
    content: PromptField(
      initialText: initialText,
      label: label,
      hint: hint,
      onChanged: (value) => text = value,
    ),
    actions: [
      AppDialogAction(label: context.l10n.commonCancel),
      AppDialogAction(label: confirmLabel, value: true),
    ],
  );
  return confirmed == true ? text.trim() : null;
}

/// Asks for a name and creates the list. Completes with the name of the new
/// list, or `null` when nothing was created.
Future<String?> showCreateListDialog(BuildContext context) async {
  final l10n = context.l10n;
  final provider = context.read<SearchProvider>();
  final name = await _promptText(
    context: context,
    title: l10n.listsNewList,
    message: l10n.listsNewListMediaOnly,
    hint: l10n.listsNameHint,
    confirmLabel: l10n.commonCreate,
  );
  if (name == null || name.isEmpty) return null;
  final taken = provider.listNames.any(
    (existing) => existing.toLowerCase() == name.toLowerCase(),
  );
  if (taken || name.toLowerCase() == 'watchlist') {
    showAppMessage(l10n.libraryListNameTaken(name));
    return null;
  }
  await provider.createList(name);
  return name;
}

/// Opens the camera to scan the QR code of a shared list. Completes with the
/// scanned link, or `null` when closed.
Future<String?> showListScanner(
  BuildContext context, {
  ListScannerBuilder? scannerBuilder,
}) {
  final l10n = context.l10n;
  return showCodeScanner(
    context,
    title: l10n.listsScanTitle,
    hint: l10n.listsScanHint,
    accept: (code) => isSharedListLink(code) ? code : null,
    builder: scannerBuilder,
  );
}

/// Asks for a share link. Completes with the list it carries, or `null` when
/// cancelled or when the link is not valid (reported to the user).
Future<SharedList?> showImportLinkDialog(BuildContext context) async {
  final l10n = context.l10n;
  final link = await _promptText(
    context: context,
    title: l10n.listsImportViaLink,
    label: l10n.listsShareLinkLabel,
    hint: l10n.listsPasteLinkHint,
    confirmLabel: l10n.commonImport,
  );
  if (link == null || link.isEmpty) return null;
  final shared = parseSharedListLink(link);
  if (shared == null) showAppMessage(l10n.listsInvalidLink);
  return shared;
}

/// Choice of the "name already taken" dialog.
enum _ImportConflictChoice { merge, createNew }

/// First name of the form `<name> (2)`, `<name> (3)`, … that no list of
/// [taken] uses (compared case-insensitively).
String nextFreeListName(String name, Iterable<String> taken) {
  final used = taken.map((n) => n.toLowerCase()).toSet();
  var suffix = 2;
  while (used.contains('${name.toLowerCase()} ($suffix)')) {
    suffix++;
  }
  return '$name ($suffix)';
}

/// Confirms the import of [shared] under an editable name, then imports it.
///
/// An empty answer falls back to the shared name, then to the localized
/// default name of an incoming list when the shared name is empty too. When
/// the chosen name matches an existing list, a second dialog lets the user
/// merge the titles into that list or import them under a new, free name (the
/// name prompt is shown again, prefilled, when they choose the latter, and the
/// conflict is reported again if the edited name is taken). Completes with the
/// name of the imported list, or `null` when cancelled.
Future<String?> confirmListImport(
  BuildContext context,
  SharedList shared,
) async {
  final l10n = context.l10n;
  final provider = context.read<SearchProvider>();
  var name = await _promptImportName(context, shared);
  while (name != null) {
    if (!context.mounted) return null;
    final existing = _existingListName(provider, name);
    if (existing == null) {
      await provider.importList(name, shared.entries);
      if (!context.mounted) return null;
      showAppMessage(l10n.libraryListImported(name));
      return name;
    }
    final choice = await showAppDialog<_ImportConflictChoice>(
      context: context,
      title: l10n.listsImportNameTakenTitle,
      message: l10n.listsImportNameTakenMessage(name),
      actions: [
        AppDialogAction(label: l10n.commonCancel),
        AppDialogAction(
          label: l10n.listsImportMergeInto(name),
          value: _ImportConflictChoice.merge,
        ),
        AppDialogAction(
          label: l10n.listsImportCreateNew,
          value: _ImportConflictChoice.createNew,
        ),
      ],
    );
    if (choice == null || !context.mounted) return null;
    switch (choice) {
      case _ImportConflictChoice.merge:
        await provider.importList(existing, shared.entries);
        if (!context.mounted) return null;
        showAppMessage(l10n.libraryListImported(existing));
        return existing;
      case _ImportConflictChoice.createNew:
        name = await _promptImportName(
          context,
          shared,
          initialText: nextFreeListName(name, provider.listNames),
        );
    }
  }
  return null;
}

/// Asks for the name under which [shared] is imported; [initialText] prefills
/// the field (the shared name when empty). An empty answer falls back to the
/// shared name, then to the localized default name of an incoming list when
/// the shared name is empty too. Completes with the trimmed name, or `null`
/// when dismissed.
Future<String?> _promptImportName(
  BuildContext context,
  SharedList shared, {
  String initialText = '',
}) async {
  final l10n = context.l10n;
  final typed = await _promptText(
    context: context,
    title: l10n.listsConfirmImport,
    message: l10n.importListMessage(shared.entries.length),
    label: l10n.importListNameLabel,
    hint: l10n.importListNameHint,
    initialText: initialText.isEmpty ? shared.name : initialText,
    confirmLabel: l10n.commonConfirm,
  );
  if (typed == null) return null;
  final fallback = shared.name.trim();
  return typed.isEmpty
      ? (fallback.isEmpty ? l10n.listsIncomingSharedTitle : fallback)
      : typed;
}

/// The stored name of the list that [name] matches (case-insensitive), or
/// `null` when [name] is free. `watchlist` is the default list and is never a
/// free name, even when it is absent from [SearchProvider.listNames] (same
/// rule as [showCreateListDialog]).
String? _existingListName(SearchProvider provider, String name) {
  if (name.toLowerCase() == 'watchlist') return 'watchlist';
  for (final existing in provider.listNames) {
    if (existing.toLowerCase() == name.toLowerCase()) return existing;
  }
  return null;
}

/// Scans a QR code, then confirms and imports the list it carries.
Future<String?> importListFromQr(
  BuildContext context, {
  ListScannerBuilder? scannerBuilder,
}) async {
  final link = await showListScanner(context, scannerBuilder: scannerBuilder);
  if (link == null || !context.mounted) return null;
  final shared = parseSharedListLink(link);
  if (shared == null) {
    showAppMessage(context.l10n.listsInvalidLink);
    return null;
  }
  return confirmListImport(context, shared);
}

/// Asks for a share link, then confirms and imports the list it carries.
Future<String?> importListFromLink(BuildContext context) async {
  final shared = await showImportLinkDialog(context);
  if (shared == null || !context.mounted) return null;
  return confirmListImport(context, shared);
}

enum _ImportSource { qr, link }

/// "Import a list": lets the user pick QR code or link, then runs the import.
/// Completes with the name of the imported list, or `null`.
Future<String?> showImportListMenu(
  BuildContext context, {
  ListScannerBuilder? scannerBuilder,
}) async {
  final l10n = context.l10n;
  final source = await showAppMenu<_ImportSource>(
    context: context,
    title: l10n.importListTitle,
    items: [
      AppMenuItem(
        value: _ImportSource.qr,
        label: l10n.listsScanQr,
        subtitle: l10n.listsScanHint,
        icon: Icons.qr_code_scanner,
      ),
      AppMenuItem(
        value: _ImportSource.link,
        label: l10n.listsImportViaLink,
        subtitle: l10n.listsPasteLinkHint,
        icon: Icons.link,
      ),
    ],
  );
  if (source == null || !context.mounted) return null;
  return switch (source) {
    _ImportSource.qr => importListFromQr(
      context,
      scannerBuilder: scannerBuilder,
    ),
    _ImportSource.link => importListFromLink(context),
  };
}
