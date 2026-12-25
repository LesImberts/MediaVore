import 'package:flutter_test/flutter_test.dart';
import 'package:mediavore/core/domain/entities/crew_member.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/domain/utils/main_credit.dart';

void main() {
  Map<String, dynamic> crew({
    Object? id,
    String name = 'Someone',
    required String job,
  }) => {if (id != null) 'id': id, 'name': name, 'job': job};

  group('pickMainCredit', () {
    test(
      'should pick the Director of a movie even when an Executive Producer is listed before it',
      () {
        final credit = pickMainCredit([
          crew(name: 'Producer', job: 'Executive Producer'),
          crew(id: 2, name: 'Real Director', job: 'Director'),
          crew(name: 'Other', job: 'Producer'),
        ], MediaType.movie);

        expect(credit, isNotNull);
        expect(credit!.name, 'Real Director');
        expect(credit.job, 'Director');
      },
    );

    test('should ignore co-directors after the first one for a movie', () {
      final credit = pickMainCredit([
        crew(id: 1, name: 'First Director', job: 'Director'),
        crew(id: 2, name: 'Second Director', job: 'Director'),
      ], MediaType.movie);

      expect(credit?.id, 1);
      expect(credit?.name, 'First Director');
    });

    test('should return null for a movie with only producers and creators', () {
      expect(
        pickMainCredit([
          crew(name: 'Producer', job: 'Producer'),
          crew(name: 'Creator', job: 'Creator'),
          crew(name: 'EP', job: 'Executive Producer'),
        ], MediaType.movie),
        isNull,
      );
    });

    test(
      'should prefer the Creator over an Executive Producer for a series',
      () {
        final credit = pickMainCredit([
          crew(name: 'EP One', job: 'Executive Producer'),
          crew(id: 2, name: 'The Creator', job: 'Creator'),
          crew(name: 'EP Two', job: 'Executive Producer'),
        ], MediaType.tv);

        expect(credit?.id, 2);
        expect(credit?.name, 'The Creator');
        expect(credit?.job, 'Creator');
      },
    );

    test('should fall back to the first Executive Producer for a series', () {
      final credit = pickMainCredit([
        crew(name: 'EP Two', job: 'Executive Producer'),
        crew(name: 'Producer', job: 'Producer'),
        crew(name: 'EP One', job: 'Executive Producer'),
      ], MediaType.tv);

      expect(credit?.name, 'EP Two');
    });

    test('should return null for a series with only a Director', () {
      expect(
        pickMainCredit([crew(name: 'Director', job: 'Director')], MediaType.tv),
        isNull,
      );
    });

    test('should return null for empty or garbage crew', () {
      expect(pickMainCredit(const [], MediaType.movie), isNull);
      expect(pickMainCredit(const [], MediaType.tv), isNull);
      expect(pickMainCredit(const [42, 'junk', null], MediaType.movie), isNull);
      expect(pickMainCredit(const [42, 'junk', null], MediaType.tv), isNull);
    });

    test('should ignore non-map entries and entries with an empty name', () {
      final credit = pickMainCredit([
        'not a map',
        42,
        crew(name: '', job: 'Director'),
        crew(name: '   ', job: 'Director'),
        crew(name: 'MissingName', job: 'Director')..remove('name'),
        crew(id: 6, name: 'Real Director', job: 'Director'),
      ], MediaType.movie);

      expect(credit?.id, 6);
      expect(credit?.name, 'Real Director');
    });

    test('should ignore entries without a job', () {
      expect(
        pickMainCredit([
          {'id': 1, 'name': 'No Job'},
        ], MediaType.movie),
        isNull,
      );
    });
  });

  group('isValidMainCredit', () {
    test('should accept null for both types (row hidden)', () {
      expect(isValidMainCredit(null, MediaType.movie), isTrue);
      expect(isValidMainCredit(null, MediaType.tv), isTrue);
    });

    test('should accept a named Director for a movie', () {
      expect(
        isValidMainCredit(
          const CrewMember(name: 'Nolan', job: 'Director'),
          MediaType.movie,
        ),
        isTrue,
      );
    });

    test('should reject non-director jobs for a movie', () {
      expect(
        isValidMainCredit(
          const CrewMember(name: 'EP', job: 'Executive Producer'),
          MediaType.movie,
        ),
        isFalse,
      );
      expect(
        isValidMainCredit(
          const CrewMember(name: 'Producer', job: 'Producer'),
          MediaType.movie,
        ),
        isFalse,
      );
      expect(
        isValidMainCredit(
          const CrewMember(name: 'Creator', job: 'Creator'),
          MediaType.movie,
        ),
        isFalse,
      );
    });

    test('should accept a Creator or an Executive Producer for a series', () {
      expect(
        isValidMainCredit(
          const CrewMember(name: 'Creator', job: 'Creator'),
          MediaType.tv,
        ),
        isTrue,
      );
      expect(
        isValidMainCredit(
          const CrewMember(name: 'EP', job: 'Executive Producer'),
          MediaType.tv,
        ),
        isTrue,
      );
    });

    test('should reject a Director for a series', () {
      expect(
        isValidMainCredit(
          const CrewMember(name: 'Director', job: 'Director'),
          MediaType.tv,
        ),
        isFalse,
      );
    });

    test('should reject the legacy N/A placeholder', () {
      expect(
        isValidMainCredit(
          const CrewMember(name: 'N/A', job: 'Director'),
          MediaType.movie,
        ),
        isFalse,
      );
      expect(
        isValidMainCredit(
          const CrewMember(name: 'N/A', job: 'Creator'),
          MediaType.tv,
        ),
        isFalse,
      );
    });

    test('should reject an empty or blank name', () {
      expect(
        isValidMainCredit(
          const CrewMember(name: '', job: 'Director'),
          MediaType.movie,
        ),
        isFalse,
      );
      expect(
        isValidMainCredit(
          const CrewMember(name: '  ', job: 'Creator'),
          MediaType.tv,
        ),
        isFalse,
      );
    });
  });
}
