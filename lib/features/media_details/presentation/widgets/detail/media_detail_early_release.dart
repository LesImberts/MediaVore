import 'package:flutter/material.dart';
import 'package:mediavore/core/domain/entities/media_item.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/widgets/app_dialog.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:provider/provider.dart';

/// Entry of the per-series "Episodes available early" setting, shown for a
/// series on its detail page. Tapping it opens a dialog that toggles the
/// setting and picks the lead (1–14 days, default 7).
///
/// The lead makes a series' episodes count as available `leadDays` before
/// their TMDB air date, which is what daily soaps broadcast in advance need.
class MediaDetailEarlyRelease extends StatelessWidget {
  const MediaDetailEarlyRelease({super.key, required this.item});

  final MediaItem item;

  /// Stepper bounds of the dialog.
  static const int minLeadDays = 1;
  static const int maxLeadDays = 14;
  static const int defaultLeadDays = 7;

  @override
  Widget build(BuildContext context) {
    if (item.mediaType != MediaType.tv) return const SizedBox.shrink();

    final provider = context.watch<SearchProvider>();
    final lead = provider.getSeriesEarlyReleaseDays(item.id);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Entry(
        label: context.l10n.seriesEarlyReleaseTitle,
        value: lead > 0
            ? context.l10n.seriesEarlyReleaseValue(lead)
            : context.l10n.seriesEarlyReleaseOff,
        onTap: () => _openDialog(context, lead),
      ),
    );
  }

  Future<void> _openDialog(BuildContext context, int currentLead) async {
    final l10n = context.l10n;
    final values = _DialogValues(
      enabled: currentLead > 0,
      leadDays: currentLead > 0 ? currentLead : defaultLeadDays,
    );

    final result = await showAppDialog<_DialogValues>(
      context: context,
      title: l10n.seriesEarlyReleaseTitle,
      subtitle: l10n.seriesEarlyReleaseDescription,
      content: StatefulBuilder(
        builder: (context, setDialogState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.seriesEarlyReleaseEnableLabel,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                Switch(
                  value: values.enabled,
                  onChanged: (value) =>
                      setDialogState(() => values.enabled = value),
                ),
              ],
            ),
            if (values.enabled) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.seriesEarlyReleaseDaysLabel,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.appColors.text2,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('early_release_minus'),
                    tooltip: l10n.seriesEarlyReleaseFewerDays,
                    onPressed: values.leadDays > minLeadDays
                        ? () => setDialogState(() => values.leadDays--)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${values.leadDays}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: const Key('early_release_plus'),
                    tooltip: l10n.seriesEarlyReleaseMoreDays,
                    onPressed: values.leadDays < maxLeadDays
                        ? () => setDialogState(() => values.leadDays++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        AppDialogAction(label: l10n.commonCancel),
        // [values] is the same instance the content mutates, so popping the
        // save action always returns the latest switch and lead.
        AppDialogAction(label: l10n.commonSave, value: values),
      ],
    );

    if (result == null || !context.mounted) return;
    await context.read<SearchProvider>().setSeriesEarlyReleaseDays(
      item.id,
      result.enabled ? result.leadDays : 0,
    );
  }
}

/// State of the "available early" dialog, mutated by its content. The save
/// action receives this same instance so the returned values are the latest
/// ones even though the actions are built once with the dialog.
class _DialogValues {
  _DialogValues({required this.enabled, required this.leadDays});

  bool enabled;
  int leadDays;
}

/// Tappable row with a label and a trailing state, matching the sections of
/// the detail page.
class _Entry extends StatelessWidget {
  const _Entry({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colors.surface2,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('detail_early_release'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                value,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.series,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: colors.text2),
            ],
          ),
        ),
      ),
    );
  }
}
