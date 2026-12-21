import 'package:flutter/material.dart';
import 'package:mediavore/core/di/injection.dart';
import 'package:mediavore/core/l10n/app_language.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/app_version.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/core/widgets/app_segmented.dart';
import 'package:mediavore/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:mediavore/features/search/domain/repositories/media_repository.dart';
import 'package:mediavore/features/settings/presentation/providers/app_update_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mediavore/features/settings/presentation/widgets/app_update_dialog.dart';
import 'package:mediavore/features/settings/presentation/widgets/palette_picker_grid.dart';
import 'package:mediavore/features/settings/presentation/widgets/theme_mode_segments.dart';
import 'package:provider/provider.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const List<String> supportedWatchProviderCountries = [
    'FR',
    'BE',
    'CH',
    'CA',
    'US',
    'GB',
    'DE',
    'ES',
    'IT',
    'AU',
    'BR',
    'JP',
    'KR',
    'NL',
    'PT',
  ];

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dropdownStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.w600,
      fontSize: 13,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          // 1. Apparence
          _SectionHeader(title: l10n.settingsSectionAppearance),

          // Language: Segmented if <= 3 options (System + <=2 languages), else dropdown
          if (supportedAppLanguages.length <= 2)
            _buildSegmentedOption<AppLanguage?>(
              context: context,
              label: l10n.settingsLanguage,
              key: const Key('settings_language_dropdown'),
              selected: settings.appLanguageOverride,
              onChanged: settings.setAppLanguage,
              segments: [
                AppSegment(value: null, label: l10n.settingsLanguageSystem),
                for (final language in supportedAppLanguages)
                  AppSegment(value: language, label: language.nativeName),
              ],
            )
          else
            ListTile(
              leading: const Icon(Icons.language),
              title: Text(l10n.settingsLanguage),
              trailing: DropdownButtonHideUnderline(
                key: const Key('settings_language_dropdown'),
                child: DropdownButton<AppLanguage?>(
                  value: settings.appLanguageOverride,
                  isDense: true,
                  padding: EdgeInsets.zero,
                  borderRadius: BorderRadius.circular(12),
                  elevation: 3,
                  onChanged: settings.setAppLanguage,
                  style: dropdownStyle,
                  alignment: Alignment.centerRight,
                  icon: const Icon(Icons.keyboard_arrow_down, size: 16),
                  items: [
                    DropdownMenuItem<AppLanguage?>(
                      child: Text(l10n.settingsLanguageSystem),
                    ),
                    for (final language in supportedAppLanguages)
                      DropdownMenuItem<AppLanguage?>(
                        value: language,
                        child: Text(language.nativeName),
                      ),
                  ],
                ),
              ),
            ),

          // Theme Mode
          _buildSegmentedOption<ThemeMode>(
            context: context,
            label: l10n.settingsThemeMode,
            key: const Key('settings_theme_mode_segmented'),
            selected: settings.themeMode,
            onChanged: settings.setThemeMode,
            segments: themeModeSegments(l10n),
          ),

          // Light Theme Palette
          PalettePickerGrid(
            label: l10n.settingsLightTheme,
            gridKey: const Key('settings_light_palette_grid'),
            selected: settings.lightPalette.id,
            palettes: AppPalette.lightPalettes,
            enabled: settings.themeMode != ThemeMode.dark,
            onChanged: settings.setLightPalette,
          ),

          // Dark Theme Palette
          PalettePickerGrid(
            label: l10n.settingsDarkTheme,
            gridKey: const Key('settings_dark_palette_grid'),
            selected: settings.darkPalette.id,
            palettes: AppPalette.darkPalettes,
            enabled: settings.themeMode != ThemeMode.light,
            onChanged: settings.setDarkPalette,
          ),
          const Divider(),

          // 2. Suivi
          _SectionHeader(title: l10n.settingsSectionTracking),
          SwitchListTile(
            key: const Key('settings_advanced_tracking'),
            title: Text(l10n.settingsAdvancedTracking),
            subtitle: Text(l10n.settingsAdvancedTrackingSubtitle),
            value: settings.advancedTracking,
            onChanged: settings.setAdvancedTracking,
          ),
          ListTile(
            key: const Key('settings_previous_episodes'),
            title: Text(l10n.settingsPreviousEpisodes),
            subtitle: Text(l10n.settingsPreviousEpisodesSubtitle),
            trailing: DropdownButtonHideUnderline(
              child: DropdownButton<PreviousEpisodesBehavior>(
                value: settings.previousEpisodes,
                isDense: true,
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(12),
                elevation: 3,
                onChanged: (val) {
                  if (val != null) settings.setPreviousEpisodes(val);
                },
                style: dropdownStyle,
                alignment: Alignment.centerRight,
                icon: const Icon(Icons.keyboard_arrow_down, size: 16),
                items: [
                  DropdownMenuItem(
                    value: PreviousEpisodesBehavior.ask,
                    child: Text(l10n.settingsPreviousEpisodesAsk),
                  ),
                  DropdownMenuItem(
                    value: PreviousEpisodesBehavior.all,
                    child: Text(l10n.settingsPreviousEpisodesAll),
                  ),
                  DropdownMenuItem(
                    value: PreviousEpisodesBehavior.one,
                    child: Text(l10n.settingsPreviousEpisodesOne),
                  ),
                ],
              ),
            ),
          ),
          SwitchListTile(
            key: const Key('settings_hide_non_released'),
            title: Text(l10n.settingsHideNonReleased),
            subtitle: Text(l10n.settingsHideNonReleasedSubtitle),
            value: settings.hideNonReleased,
            onChanged: settings.setHideNonReleased,
          ),
          SwitchListTile(
            key: const Key('settings_stack_sagas'),
            title: Text(l10n.listsStackSagas),
            subtitle: Text(l10n.listsStackSagasHint),
            value: settings.stackSagas,
            onChanged: settings.setStackSagas,
          ),
          ListTile(
            key: const Key('settings_watch_providers_country_tile'),
            leading: const Icon(Icons.public),
            title: Text(l10n.settingsWatchProvidersCountry),
            subtitle: Text(l10n.settingsWatchProvidersCountrySubtitle),
            trailing: DropdownButtonHideUnderline(
              key: const Key('settings_watch_providers_country_dropdown'),
              child: DropdownButton<String?>(
                value: settings.watchProvidersCountry,
                isDense: true,
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(12),
                elevation: 3,
                onChanged: settings.setWatchProvidersCountry,
                style: dropdownStyle,
                alignment: Alignment.centerRight,
                icon: const Icon(Icons.keyboard_arrow_down, size: 16),
                items: [
                  DropdownMenuItem<String?>(
                    child: Text(
                      l10n.settingsWatchProvidersCountrySystem(
                        l10n.detailCountryName(
                          settings.resolveWatchProvidersCountry(),
                        ),
                      ),
                    ),
                  ),
                  for (final code in [
                    ...supportedWatchProviderCountries,
                    if (settings.watchProvidersCountry != null &&
                        !supportedWatchProviderCountries.contains(
                          settings.watchProvidersCountry,
                        ))
                      settings.watchProvidersCountry!,
                  ])
                    DropdownMenuItem<String?>(
                      value: code,
                      child: Text(l10n.detailCountryName(code)),
                    ),
                ],
              ),
            ),
          ),
          SwitchListTile(
            key: const Key('settings_swipe_mode_switch'),
            title: Text(l10n.swiperSettingTitle),
            subtitle: Text(l10n.swiperSettingSubtitle),
            value: settings.isSwipeModeEnabled,
            onChanged: settings.setSwipeModeEnabled,
          ),
          if (settings.isSwipeModeEnabled) const _SwipeResetTile(),
          const Divider(),

          // 3. À propos
          _SectionHeader(title: l10n.settingsSectionAbout),
          ListTile(
            key: const Key('settings_review_onboarding'),
            leading: const Icon(Icons.waving_hand_outlined),
            title: Text(l10n.settingsReviewOnboarding),
            subtitle: Text(l10n.settingsReviewOnboardingSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => const OnboardingPage(reviewOnly: true),
              ),
            ),
          ),
          // In-app updates exist only in the GitHub APK (see main.dart).
          if (context.read<AppUpdateProvider?>() != null) ...[
            SwitchListTile(
              key: const Key('settings_auto_check_updates_switch'),
              title: Text(l10n.settingsAutoCheckUpdates),
              subtitle: Text(l10n.settingsAutoCheckUpdatesSubtitle),
              value: settings.autoCheckUpdates,
              onChanged: settings.setAutoCheckUpdates,
            ),
            const _AppUpdateTile(),
          ],
          AboutListTile(
            icon: const Icon(Icons.info_outline),
            applicationName: l10n.appTitle,
            applicationVersion: appVersion,
            aboutBoxChildren: [
              Text(l10n.settingsAboutDescription),
              const SizedBox(height: 8),
              Text(l10n.settingsAboutJustWatch),
              const SizedBox(height: 8),
              Text(l10n.settingsAboutTmdb),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedOption<T>({
    required BuildContext context,
    required String label,
    required Key key,
    required T selected,
    required List<AppSegment<T>> segments,
    required ValueChanged<T> onChanged,
    bool enabled = true,
  }) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            IgnorePointer(
              ignoring: !enabled,
              child: AppSegmented<T>(
                key: key,
                segments: segments,
                selected: selected,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwipeResetTile extends StatefulWidget {
  const _SwipeResetTile();

  @override
  State<_SwipeResetTile> createState() => _SwipeResetTileState();
}

class _SwipeResetTileState extends State<_SwipeResetTile> {
  int _discardedCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    try {
      if (locator.isRegistered<MediaRepository>()) {
        final decisions = await locator<MediaRepository>().getSwipeDecisions();
        if (mounted) {
          setState(() {
            _discardedCount = decisions
                .where((d) => d.decision == 'discarded')
                .length;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _confirmReset(BuildContext context) {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.swiperResetConfirmTitle),
        content: Text(l10n.swiperResetConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const Key('settings_swipe_reset_confirm'),
            onPressed: () async {
              Navigator.pop(ctx);
              if (locator.isRegistered<MediaRepository>()) {
                await locator<MediaRepository>().clearAllSwipeDecisions();
              }
              if (mounted) {
                setState(() => _discardedCount = 0);
                showAppMessage(l10n.swiperResetSuccessToast);
              }
            },
            child: Text(l10n.swiperResetButton),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: const Key('settings_swipe_reset_tile'),
      leading: const Icon(Icons.swipe),
      title: Text(l10n.swiperTitle),
      subtitle: Text(
        _isLoading ? '…' : l10n.swiperDiscardedCount(_discardedCount),
      ),
      trailing: TextButton(
        key: const Key('settings_swipe_reset_button'),
        onPressed: () => _confirmReset(context),
        child: Text(l10n.swiperResetButton),
      ),
    );
  }
}

class _AppUpdateTile extends StatelessWidget {
  const _AppUpdateTile();

  Future<void> _onTap(BuildContext context, AppUpdateProvider provider) async {
    final l10n = context.l10n;
    if (provider.availableRelease != null &&
        (provider.status == AppUpdateStatus.available ||
            provider.status == AppUpdateStatus.readyToInstall)) {
      await showDialog<void>(
        context: context,
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: AppUpdateDialog(release: provider.availableRelease!),
        ),
      );
      return;
    }

    final hasUpdate = await provider.checkForUpdate();
    if (!context.mounted) return;

    if (hasUpdate && provider.availableRelease != null) {
      await showDialog<void>(
        context: context,
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: AppUpdateDialog(release: provider.availableRelease!),
        ),
      );
    } else if (provider.status == AppUpdateStatus.upToDate) {
      showAppMessage(l10n.updateUpToDate(appVersion));
    } else if (provider.status == AppUpdateStatus.error) {
      showAppMessage(appUpdateErrorMessage(l10n, provider.errorKind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final updateProvider = context.watch<AppUpdateProvider?>();
    final isChecking = updateProvider?.status == AppUpdateStatus.checking;
    final availableRelease = updateProvider?.availableRelease;

    final String subtitle;
    if (isChecking) {
      subtitle = l10n.updateChecking;
    } else if (availableRelease != null) {
      subtitle = l10n.updateAvailableTitle(availableRelease.tagName);
    } else {
      subtitle = l10n.settingsCurrentVersion(appVersion);
    }

    return ListTile(
      key: const Key('settings_check_updates_tile'),
      leading: const Icon(Icons.system_update_outlined),
      title: Text(l10n.settingsCheckForUpdates),
      subtitle: Text(subtitle),
      trailing: isChecking
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : availableRelease != null
          ? Icon(
              Icons.new_releases_outlined,
              color: Theme.of(context).colorScheme.primary,
            )
          : null,
      onTap: updateProvider == null || updateProvider.isBusy
          ? null
          : () => _onTap(context, updateProvider),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
