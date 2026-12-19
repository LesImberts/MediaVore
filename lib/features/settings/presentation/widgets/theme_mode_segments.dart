import 'package:flutter/material.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';

/// The System / Light / Dark choices of an [AppSegmented<ThemeMode>].
///
/// Shared between the Settings page and the onboarding Welcome step so the
/// labels, icons and order never drift apart.
List<AppSegment<ThemeMode>> themeModeSegments(AppLocalizations l10n) => [
  AppSegment(
    value: ThemeMode.system,
    label: l10n.settingsThemeModeSystem,
    icon: Icons.brightness_auto,
  ),
  AppSegment(
    value: ThemeMode.light,
    label: l10n.settingsThemeModeLight,
    icon: Icons.light_mode,
  ),
  AppSegment(
    value: ThemeMode.dark,
    label: l10n.settingsThemeModeDark,
    icon: Icons.dark_mode,
  ),
];
