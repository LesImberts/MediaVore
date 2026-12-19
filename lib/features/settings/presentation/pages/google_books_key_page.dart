import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/features/settings/presentation/pages/tmdb_credential_page.dart'
    show openUrlExternally, UrlOpener;

/// Google Cloud console page that enables the Books API for a project.
final Uri googleBooksEnableApiUri = Uri.parse(
  'https://console.cloud.google.com/apis/library/books.googleapis.com',
);

/// Google Cloud console page listing a project's API keys.
final Uri googleCloudCredentialsUri = Uri.parse(
  'https://console.cloud.google.com/apis/credentials',
);

/// Lets the user save or remove the Google Books API key used as the ISBN
/// lookup fallback, with step-by-step instructions on how to create one.
///
/// Pops `true` once a key was saved (or removed), `false`/`null` when the
/// user left without saving.
class GoogleBooksKeyPage extends StatefulWidget {
  /// Overridable for tests; defaults to the registered [GoogleBooksKeyStore].
  final GoogleBooksKeyStore? keyStore;

  /// Overridable for tests; defaults to `url_launcher`.
  final UrlOpener openUrl;

  const GoogleBooksKeyPage({
    super.key,
    this.keyStore,
    this.openUrl = openUrlExternally,
  });

  @override
  State<GoogleBooksKeyPage> createState() => _GoogleBooksKeyPageState();
}

class _GoogleBooksKeyPageState extends State<GoogleBooksKeyPage> {
  late final GoogleBooksKeyStore _keyStore;
  late final TextEditingController _controller;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _keyStore = widget.keyStore ?? locator<GoogleBooksKeyStore>();
    _controller = TextEditingController(text: _keyStore.value)
      ..addListener(_onTextChanged);
  }

  /// Rebuilds on every keystroke so the save button tracks the field content.
  void _onTextChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Opens [uri] in the browser; when that fails, copies the link instead so
  /// the user can still reach the console.
  Future<void> _openUrl(Uri uri) async {
    final opened = await widget.openUrl(uri);
    if (opened || !mounted) return;
    final url = uri.toString();
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.tmdbCredentialLinkCopied(url))),
    );
  }

  Future<void> _save() async {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    FocusScope.of(context).unfocus();
    await _keyStore.save(value);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.googleBooksKeySaved)));
    Navigator.of(context).pop(true);
  }

  Future<void> _remove() async {
    await _keyStore.save('');
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final hasText = _controller.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsGoogleBooksCredential)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l10n.googleBooksKeyExplanation,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            Text(
              l10n.googleBooksKeyStepsTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            _StepTile(number: 1, text: l10n.googleBooksKeyStep1),
            const SizedBox(height: 12),
            _StepTile(
              number: 2,
              text: l10n.googleBooksKeyStep2,
              highlight: true,
              action: OutlinedButton.icon(
                key: const Key('google_books_key_open_enable_api'),
                icon: const Icon(Icons.open_in_new),
                label: Text(l10n.googleBooksKeyEnableApi),
                onPressed: () => _openUrl(googleBooksEnableApiUri),
              ),
            ),
            const SizedBox(height: 12),
            _StepTile(
              number: 3,
              text: l10n.googleBooksKeyStep3,
              action: OutlinedButton.icon(
                key: const Key('google_books_key_open_credentials'),
                icon: const Icon(Icons.open_in_new),
                label: Text(l10n.googleBooksKeyOpenCredentials),
                onPressed: () => _openUrl(googleCloudCredentialsUri),
              ),
            ),
            const SizedBox(height: 12),
            _StepTile(number: 4, text: l10n.googleBooksKeyStep4),
            const SizedBox(height: 12),
            _StepTile(number: 5, text: l10n.googleBooksKeyStep5),
            const SizedBox(height: 16),
            Text(
              l10n.googleBooksKeyFreeNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              key: const Key('google_books_key_field'),
              controller: _controller,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                hintText: l10n.googleBooksKeyHint,
                border: const OutlineInputBorder(),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const Key('google_books_key_visibility'),
                      tooltip: _obscure
                          ? l10n.tmdbCredentialShow
                          : l10n.tmdbCredentialHide,
                      icon: Icon(
                        _obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('google_books_key_save'),
              icon: const Icon(Icons.check),
              label: Text(l10n.commonSave),
              onPressed: hasText ? _save : null,
            ),
            if (_keyStore.hasValue)
              TextButton(
                key: const Key('google_books_key_remove'),
                onPressed: _remove,
                child: Text(l10n.googleBooksKeyRemove),
              ),
          ],
        ),
      ),
    );
  }
}

/// One numbered step of the how-to, a circled number next to its text.
///
/// [highlight] marks the step as a prerequisite: it gets a primary container
/// card and an explicit « do this first » label.
class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.text,
    this.highlight = false,
    this.action,
  });

  final int number;
  final String text;

  /// Whether the step is a prerequisite shown as a highlighted card.
  final bool highlight;

  /// Optional button below the step text (opens the matching console page).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: highlight
              ? colors.primary
              : colors.surfaceContainerHighest,
          child: Text(
            '$number',
            style: theme.textTheme.labelMedium?.copyWith(
              color: highlight ? colors.onPrimary : colors.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: highlight ? colors.onPrimaryContainer : null,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 8), action!],
            ],
          ),
        ),
      ],
    );

    if (!highlight) return row;

    return Card(
      margin: EdgeInsets.zero,
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                context.l10n.googleBooksKeyFirstLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            row,
          ],
        ),
      ),
    );
  }
}
