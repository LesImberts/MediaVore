/// Centralized SharedPreferences and local storage key constants.
abstract final class StorageKeys {
  static const String togetherChoicesKey = 'together_choices_count';
  static const String manualMediaNextIdKey = 'manual_media_next_id';

  /// Whether the « add a Google Books API key » dialog was dismissed for good.
  static const String googleBooksKeyPromptDismissed =
      'google_books_key_prompt_dismissed';
}
