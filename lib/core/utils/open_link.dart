import 'package:url_launcher/url_launcher.dart';

/// Opens [rawUrl] in an external application (the system browser).
///
/// Shared by the media detail page (manual media "open link") and the episode
/// rows of a manual video series, so both keep the same launch behaviour.
Future<void> openExternalUrl(String rawUrl) async {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
