import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Holds a single secret (an API key or token) in the platform secure storage
/// (Keychain on iOS, Keystore-backed on Android).
///
/// The value is cached in memory after [load] so callers can read it
/// synchronously.
class SecureValueStore {
  SecureValueStore._(this.secureStorageKey, this._secureStorage, this._value);

  /// Key this store reads and writes in the secure storage.
  final String secureStorageKey;

  final FlutterSecureStorage _secureStorage;
  String _value;

  /// Reads the value stored under [key] from secure storage; a failing
  /// keystore yields an empty value instead of crashing.
  static Future<SecureValueStore> load({
    required String key,
    required FlutterSecureStorage secureStorage,
  }) async {
    var value = '';
    try {
      value = await secureStorage.read(key: key) ?? '';
    } catch (e) {
      debugPrint('[SecureValueStore] secure read failed for "$key": $e');
    }
    return SecureValueStore._(key, secureStorage, value);
  }

  /// The stored value, or an empty string when none is set.
  String get value => _value;

  /// Whether a value is set.
  bool get hasValue => _value.trim().isNotEmpty;

  /// Persists [value] (trimmed) in secure storage; an empty value deletes it.
  Future<void> save(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      await _secureStorage.delete(key: secureStorageKey);
    } else {
      await _secureStorage.write(key: secureStorageKey, value: trimmed);
    }
    _value = trimmed;
  }
}
