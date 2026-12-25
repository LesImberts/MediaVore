import 'dart:async';
import 'dart:collection';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:mediavore/core/l10n/l10n.dart';
import 'package:mediavore/core/navigation/app_tab.dart';
import 'package:mediavore/core/navigation/app_tab_bar.dart';
import 'package:mediavore/core/theme/app_palette.dart';
import 'package:mediavore/core/utils/list_share_codec.dart';
import 'package:mediavore/core/widgets/app_message.dart';
import 'package:mediavore/features/achievements/domain/entities/achievement.dart';
import 'package:mediavore/features/achievements/presentation/pages/achievements_page.dart';
import 'package:mediavore/features/achievements/presentation/providers/achievement_provider.dart';
import 'package:mediavore/features/home/presentation/pages/home_page.dart';
import 'package:mediavore/features/library/presentation/pages/library_page.dart';
import 'package:mediavore/features/media_details/presentation/pages/media_detail_page.dart';
import 'package:mediavore/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:mediavore/features/profile/presentation/pages/profile_page.dart';
import 'package:mediavore/features/search/presentation/pages/search_page.dart';
import 'package:mediavore/features/search/presentation/providers/search_provider.dart';
import 'package:mediavore/features/search/presentation/widgets/incoming_list_sheet.dart';
import 'package:mediavore/features/settings/presentation/providers/app_update_provider.dart';
import 'package:mediavore/features/settings/presentation/providers/settings_provider.dart';
import 'package:mediavore/features/settings/presentation/widgets/app_update_dialog.dart';
import 'package:mediavore/features/together/presentation/pages/together_page.dart';
import 'package:mediavore/features/together/presentation/providers/together_session_provider.dart';
import 'package:provider/provider.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key, this.tabs});

  /// Tabs of the shell, in order; [AppTab.visibleTabs] by default.
  final List<AppTab>? tabs;

  /// How long after the first frame the background cache warm-up starts, so
  /// the Home screen renders first.
  static const Duration warmupDelay = Duration(seconds: 3);

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  StreamSubscription<void>? _achievementSubscription;
  Timer? _warmupTimer;

  // Achievement queue logic
  final Queue<List<Achievement>> _achievementQueue = Queue<List<Achievement>>();
  bool _isProcessingQueue = false;
  OverlayEntry? _currentNotification;

  /// Completes when the banner on screen goes away; the queue waits on it.
  Completer<void>? _notificationDone;

  bool _isOnboardingActive = false;
  Uri? _pendingDeepLink;

  List<AppTab> get _tabs => widget.tabs ?? AppTab.visibleTabs;

  /// Provisional content of each tab; every epic then replaces its own.
  Widget _pageFor(AppTab tab) => switch (tab) {
    AppTab.home => HomePage(showTogetherLink: _tabs.contains(AppTab.together)),
    AppTab.discover => const SearchPage(),
    AppTab.library => const LibraryPage(),
    AppTab.together => const TogetherPage(),
    AppTab.me => const ProfilePage(),
  };

  /// Pages instantiated so far, one per visited tab; built lazily on first
  /// visit so startup only builds the Home screen.
  final Map<AppTab, Widget> _pages = {};

  /// Tabs already built once; their pages keep their state across switches.
  final Set<AppTab> _visited = {};

  @override
  void initState() {
    super.initState();
    // Set before any deep link can arrive, so a share link opened on a cold
    // first launch waits for the onboarding instead of racing it.
    _isOnboardingActive = !context.read<SettingsProvider>().onboardingCompleted;
    _initDeepLinks();

    // Listen for achievements
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AchievementProvider>();
      _achievementSubscription = provider.onAchievementUnlocked.listen(
        _queueAchievementNotification,
      );

      // Background cache warm-up, deferred so the first frame is not blocked.
      _warmupTimer = Timer(MainPage.warmupDelay, () {
        if (!mounted) return;
        unawaited(context.read<SearchProvider>().startAutomaticCacheWarmup());
      });

      if (_isOnboardingActive) {
        unawaited(_showOnboarding());
      } else if (context.read<SettingsProvider>().autoCheckUpdates) {
        final updateProvider = context.read<AppUpdateProvider?>();
        if (updateProvider != null && !updateProvider.hasCheckedOnStartup) {
          unawaited(_checkForAppUpdateOnStartup(updateProvider));
        }
      }
    });
  }

  @override
  void dispose() {
    _warmupTimer?.cancel();
    _linkSubscription?.cancel();
    _achievementSubscription?.cancel();
    _achievementQueue.clear();
    _closeNotification();
    super.dispose();
  }

  Future<void> _checkForAppUpdateOnStartup(
    AppUpdateProvider updateProvider,
  ) async {
    final hasUpdate = await updateProvider.checkForUpdate(silent: true);
    if (!mounted || !hasUpdate) return;
    final release = updateProvider.availableRelease;
    if (release == null) return;
    final l10n = context.l10n;
    showAppMessage(
      l10n.updateAvailableBanner(release.tagName),
      actionLabel: l10n.updateViewAction,
      onAction: () {
        if (!mounted) return;
        showDialog<void>(
          context: context,
          builder: (_) => ChangeNotifierProvider.value(
            value: updateProvider,
            child: AppUpdateDialog(release: release),
          ),
        );
      },
    );
  }

  void _queueAchievementNotification(List<Achievement> batch) {
    if (batch.isEmpty) return;
    final pending = _achievementQueue.expand((e) => e).toList()..addAll(batch);
    if (pending.length > AchievementProvider.groupThreshold) {
      _achievementQueue
        ..clear()
        ..add(pending);
    } else {
      for (final achievement in batch) {
        _achievementQueue.add([achievement]);
      }
    }
    if (!_isProcessingQueue) {
      _processAchievementQueue();
    }
  }

  Future<void> _processAchievementQueue() async {
    if (_achievementQueue.isEmpty || !mounted) {
      _isProcessingQueue = false;
      return;
    }

    _isProcessingQueue = true;
    final batch = _achievementQueue.removeFirst();

    await _showTopNotification(batch);

    if (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      unawaited(_processAchievementQueue());
    }
  }

  Future<void> _showTopNotification(List<Achievement> batch) async {
    if (!mounted || batch.isEmpty) return;

    final completer = _notificationDone = Completer<void>();
    final mainPageContext = context;
    final key = batch.length > 1
        ? const ValueKey('achievement_banner_grouped')
        : ValueKey('achievement_banner_${batch.single.id}');

    _currentNotification = OverlayEntry(
      builder: (context) => _AchievementTopBanner(
        key: key,
        achievements: batch,
        mainPageContext: mainPageContext,
        onDismiss: _closeNotification,
      ),
    );

    Overlay.of(context).insert(_currentNotification!);

    return completer.future;
  }

  /// Removes the banner on screen, if any, and releases the queue. Runs once
  /// per banner whatever closes it first (its dismissal, page disposed).
  void _closeNotification() {
    _currentNotification?.remove();
    _currentNotification = null;
    final done = _notificationDone;
    _notificationDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _initDeepLinks() {
    _appLinks = AppLinks();

    // The native side keeps the launch link in its pendingLinks while Dart is
    // not listening and replays it on the first onListen, so the stream
    // already delivers the initial link: reading getInitialLink as well would
    // handle a cold-start share link twice.
    _linkSubscription = _appLinks.uriLinkStream.listen(
      _handleLink,
      onError: (Object e) {
        debugPrint('[MainPage] deep link stream error: $e');
      },
    );
  }

  void _handleLink(Uri uri) {
    if (uri.path == '/share' ||
        (uri.scheme == 'mediavore' && uri.host == 'share')) {
      if (_isOnboardingActive) {
        _pendingDeepLink = uri;
        return;
      }
      final payload = ListShareCodec.decodeUri(uri);
      if (payload == null || payload.entries.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.shareLinkNothingToImport)),
          );
        }
        return;
      }
      showIncomingListOptionsSheet(
        context: context,
        payload: payload,
        onImportComplete: () {
          if (mounted) {
            final provider = context.read<SearchProvider>();
            provider.openLibrary(LibrarySection.lists);
          }
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final requested = context.select<SearchProvider, AppTab>(
      (provider) => provider.selectedTab,
    );
    // A tab that is not shown (see kShowTogetherTab) falls back to the first.
    final selected = tabs.contains(requested) ? requested : tabs.first;
    _visited.add(selected);
    // A running vote is full screen: no tab can be tapped by accident.
    final voting = context.select<TogetherSessionProvider, bool>(
      (session) => session.isVoting,
    );

    return Scaffold(
      primary: false,
      body: IndexedStack(
        index: tabs.indexOf(selected),
        children: [
          for (final tab in tabs)
            _visited.contains(tab)
                ? _pages.putIfAbsent(tab, () => _pageFor(tab))
                : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: voting
          ? null
          : AppTabBar(
              tabs: tabs,
              selected: selected,
              onSelected: context.read<SearchProvider>().setSelectedTab,
              onReselected: context.read<SearchProvider>().reselectTab,
            ),
    );
  }

  /// First-launch onboarding; replays any deep link received meanwhile.
  Future<void> _showOnboarding() async {
    try {
      await _pushOnboarding();
    } finally {
      _finishOnboardingWait();
    }
  }

  Future<void> _pushOnboarding() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const OnboardingPage(),
      ),
    );
    if (!mounted) return;

    if (context.read<SettingsProvider>().tmdbApiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.tmdbCredentialLater),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _finishOnboardingWait() {
    _isOnboardingActive = false;
    final pending = _pendingDeepLink;
    _pendingDeepLink = null;
    if (pending != null && mounted) {
      _handleLink(pending);
    }
  }
}

class _AchievementTopBanner extends StatefulWidget {
  final List<Achievement> achievements;
  final BuildContext mainPageContext;
  final VoidCallback onDismiss;

  const _AchievementTopBanner({
    super.key,
    required this.achievements,
    required this.mainPageContext,
    required this.onDismiss,
  });

  @override
  State<_AchievementTopBanner> createState() => _AchievementTopBannerState();
}

class _AchievementTopBannerState extends State<_AchievementTopBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _offsetAnimation;

  /// Dismisses the banner after 4 s.
  Timer? _autoDismiss;

  /// Set by the first dismissal (tap, swipe, timer); later ones are ignored.
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _offsetAnimation = Tween<Offset>(
      begin: const Offset(0.0, -1.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

    _controller.forward();
    _autoDismiss = Timer(const Duration(seconds: 4), _handleDismiss);
  }

  @override
  void dispose() {
    _autoDismiss?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleDismiss() async {
    if (_dismissing) return;
    _dismissing = true;
    _autoDismiss?.cancel();
    await _controller.reverse();
    if (!mounted) return;
    widget.onDismiss();
  }

  bool get _isGrouped => widget.achievements.length > 1;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final onToast = colors.onPrimary;
    final statusBarHeight = MediaQuery.of(context).padding.top;
    const appBarHeight = kToolbarHeight;

    // Determine current route context
    final route = ModalRoute.of(widget.mainPageContext);
    final isMainPageCurrent = route?.isCurrent ?? true;

    // Check if we are on MediaDetailPage.
    // MediaDetailPage uses Scaffold, so it has its own AppBar.
    // We can check the route name if defined, but usually checking the widget type in the route settings works.
    final bool isMediaDetails =
        route?.settings.name == '/media_details' ||
        (route is MaterialPageRoute &&
            route.builder(context) is MediaDetailPage);

    double topOffset = statusBarHeight + appBarHeight + 8;

    if (isMainPageCurrent) {
      final provider = widget.mainPageContext.read<SearchProvider>();
      if (provider.selectedTab == AppTab.library) {
        // Library title, segment and type chips instead of an app bar, plus
        // the app bar and the search bar of the history.
        topOffset += 96;
        if (provider.librarySection == LibrarySection.history) {
          topOffset += 116;
        }
      }
    } else if (isMediaDetails) {
      // MediaDetailPage has a pinned SliverAppBar that expands.
      // We'll give it a bit more clearance so it doesn't cover the title when pinned.
      topOffset += 8;
    }

    return Positioned(
      top: topOffset,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _offsetAnimation,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: () {
              if (_dismissing) return;
              AchievementsPage.showAchievement(
                Navigator.of(context),
                _isGrouped ? null : widget.achievements.single.id,
              );
              unawaited(_handleDismiss());
            },
            onVerticalDragUpdate: (details) {
              if (details.primaryDelta! < -10) {
                unawaited(_handleDismiss());
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(Icons.emoji_events, color: onToast, size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isGrouped
                              ? context.l10n.achievementsGroupedUnlockedTitle(
                                  widget.achievements.length,
                                )
                              : widget.achievements.single.tier != null
                              ? context.l10n.achievementLevelUnlocked(
                                  widget.achievements.single.tier!,
                                )
                              : context.l10n.achievementUnlocked,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: onToast,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          _isGrouped
                              ? context.l10n.achievementsGroupedUnlockedSubtitle
                              : widget.achievements.single.titleFor(
                                  context.l10n.localeName,
                                ),
                          style: TextStyle(color: onToast, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close,
                      color: onToast.withValues(alpha: 0.7),
                      size: 20,
                    ),
                    tooltip: context.l10n.commonClose,
                    onPressed: () => unawaited(_handleDismiss()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
