import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/features/settings/presentation/pages/tmdb_credential_page.dart'
    show openUrlExternally, UrlOpener;

/// Page where a user can request a Google Books API key.
final Uri googleBooksApiSettingsUri = Uri.parse(
  'https://developers.google.com/books/docs/v1/using#APIKey',
);

/// Lets the user save or remove the Google Books API key used as the ISBN
/// lookup fallback.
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

  Future<void> _openApiPage() async {
    final opened = await widget.openUrl(googleBooksApiSettingsUri);
    if (opened || !mounted) return;
    final url = googleBooksApiSettingsUri.toString();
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
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('google_books_key_open_api_page'),
              icon: const Icon(Icons.open_in_new),
              label: Text(l10n.googleBooksKeyOpen),
              onPressed: _openApiPage,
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
