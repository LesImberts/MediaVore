import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/security/google_books_key_store.dart';
import 'package:mediavore/core/security/secure_value_store.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';

void main() {
  late MockFlutterSecureStorage secure;

  const key = GoogleBooksKeyStore.secureStorageKey;

  setUp(() {
    secure = MockFlutterSecureStorage();
    when(
      () => secure.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) => Future.value());
    when(
      () => secure.delete(key: any(named: 'key')),
    ).thenAnswer((_) => Future.value());
  });

  group('SecureValueStore.load', () {
    test('should read the value stored under the given key', () async {
      when(() => secure.read(key: key)).thenAnswer((_) async => 'secret');

      final store = await SecureValueStore.load(
        key: key,
        secureStorage: secure,
      );

      expect(store.value, 'secret');
      expect(store.hasValue, isTrue);
    });

    test('should be empty when nothing is stored', () async {
      when(() => secure.read(key: key)).thenAnswer((_) async => null);

      final store = await SecureValueStore.load(
        key: key,
        secureStorage: secure,
      );

      expect(store.value, '');
      expect(store.hasValue, isFalse);
    });

    test(
      'should fall back to an empty value when the secure read fails',
      () async {
        when(() => secure.read(key: key)).thenThrow(Exception('corrupted'));

        final store = await SecureValueStore.load(
          key: key,
          secureStorage: secure,
        );

        expect(store.value, '');
        expect(store.hasValue, isFalse);
      },
    );
  });

  group('SecureValueStore.save', () {
    late SecureValueStore store;

    setUp(() async {
      when(() => secure.read(key: key)).thenAnswer((_) async => null);
      store = await SecureValueStore.load(key: key, secureStorage: secure);
    });

    test('should write the trimmed value to secure storage', () async {
      await store.save('  token  ');

      expect(store.value, 'token');
      expect(store.hasValue, isTrue);
      verify(() => secure.write(key: key, value: 'token')).called(1);
    });

    test('should delete the entry when saving an empty value', () async {
      await store.save('   ');

      expect(store.value, '');
      expect(store.hasValue, isFalse);
      verify(() => secure.delete(key: key)).called(1);
    });
  });

  group('GoogleBooksKeyStore', () {
    test('should wrap the secure value under its own key', () async {
      when(() => secure.read(key: key)).thenAnswer((_) async => 'api-key');

      final store = await GoogleBooksKeyStore.load(secureStorage: secure);

      expect(store.value, 'api-key');
      expect(store.hasValue, isTrue);
    });

    test('should save through the underlying secure store', () async {
      when(() => secure.read(key: key)).thenAnswer((_) async => '');
      final store = await GoogleBooksKeyStore.load(secureStorage: secure);

      await store.save(' new-key ');

      expect(store.value, 'new-key');
      verify(() => secure.write(key: key, value: 'new-key')).called(1);
    });
  });
}
