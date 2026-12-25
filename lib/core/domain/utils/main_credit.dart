/// One shared, pure rule for the crew member behind the detail page's
/// director (movie) and creator (series) row.
///
/// A movie is credited to its first `Director`; a series to its `Creator`
/// (injected from `created_by` by the data source) and, failing that, to its
/// first `Executive Producer`, both in TMDB order.
library;

import 'package:mediavore/core/domain/entities/crew_member.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';

/// The main credit of [crew] for [type], or `null` when no member qualifies.
///
/// Entries that are not JSON maps and entries with an empty name are ignored.
/// There is no 'N/A' placeholder anymore: `null` means "no main credit" and
/// the detail row is hidden.
CrewMember? pickMainCredit(Iterable<dynamic> crew, MediaType type) {
  CrewMember? firstWithJob(Iterable<dynamic> entries, String job) {
    for (final raw in entries) {
      if (raw is! Map) continue;
      final name = raw['name'];
      if (name is! String || name.trim().isEmpty) continue;
      if (raw['job'] != job) continue;
      return CrewMember.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  if (type == MediaType.tv) {
    // `Creator` first (the data source injects `created_by` at the front of
    // the crew), then the first `Executive Producer`.
    return firstWithJob(crew, 'Creator') ??
        firstWithJob(crew, 'Executive Producer');
  }
  return firstWithJob(crew, 'Director');
}

/// Whether [credit] is a displayable main credit for [type].
///
/// `null` is valid (the detail row is hidden). Otherwise the job must be one
/// allowed for the type (movie: `Director`; tv: `Creator` or
/// `Executive Producer`) and the name must be non-empty and not the legacy
/// 'N/A' placeholder.
bool isValidMainCredit(CrewMember? credit, MediaType type) {
  if (credit == null) return true;
  final jobAllowed = type == MediaType.tv
      ? (credit.job == 'Creator' || credit.job == 'Executive Producer')
      : credit.job == 'Director';
  if (!jobAllowed) return false;
  final name = credit.name.trim();
  return name.isNotEmpty && name != 'N/A';
}
