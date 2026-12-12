import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mediavore/core/security/secure_value_store.dart';

/// Holds the Google Books API key used as the fallback of ISBN lookups, in
/// the platform secure storage.
class GoogleBooksKeyStore {
  /// Key used in the secure storage.
  static const secureStorageKey = 'googleBooksApiKey';

  final SecureValueStore _store;

  GoogleBooksKeyStore._(this._store);

  /// Reads the key from secure storage; a failing keystore yields an empty
  /// value instead of crashing.
  static Future<GoogleBooksKeyStore> load({
    required FlutterSecureStorage secureStorage,
  }) async {
    final store = await SecureValueStore.load(
      key: secureStorageKey,
      secureStorage: secureStorage,
    );
    return GoogleBooksKeyStore._(store);
  }

  /// The stored key, or an empty string when none is set.
  String get value => _store.value;

  /// Whether a key is set. Google Books callers bail out without one.
  bool get hasValue => _store.hasValue;

  /// Persists [value] (trimmed) in secure storage; an empty value deletes it.
  Future<void> save(String value) => _store.save(value);
}
