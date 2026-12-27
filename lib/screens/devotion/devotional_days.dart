import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/screens/speech/speech.dart';
import 'package:youth_guide/service/database/ad_helper.dart';
import 'package:youth_guide/service/notifications/reminder_service.dart';
import 'package:youth_guide/service/providers/devotional_provider.dart';
import 'package:youth_guide/service/providers/reminder_provider.dart';
import 'package:youth_guide/utils/app_theme/calendar_styles.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

import 'devotional_page.dart';

/// The app's home screen: today's devotional, then a calendar for any other day.
///
/// Rewritten from a screen that queried Firestore from inside `build()`. The
/// fetch now lives in [DevotionalProvider] and happens once per year.
class DevotionalCalendarPage extends StatefulWidget {
  const DevotionalCalendarPage({super.key});

  @override
  State<DevotionalCalendarPage> createState() => _DevotionalCalendarPageState();
}

class _DevotionalCalendarPageState extends State<DevotionalCalendarPage> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay = DateTime.now();

  BannerAd? _bannerAd;
  bool _adLoaded = false;
  bool _promptChecked = false;

  @override
  void initState() {
    super.initState();
    _loadAd();
    DevotionalReminderService.instance.pendingDatePayload
        .addListener(_onNotificationPayload);

    // Deferred to after the first frame so the provider's notifyListeners does
    // not fire during build.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = context.read<DevotionalProvider>();
      final reminders = context.read<ReminderProvider>();

      await provider.load();
      if (!mounted) return;

      await reminders.syncNotifications(
        devotionalForDate: provider.forDate,
        requestPermissionIfFirstRun: true,
      );
      if (!mounted) return;

      if (!_handlePendingNotification(provider)) {
        await _maybeShowDailyPrompt(provider, reminders);
      }
    });
  }

  void _onNotificationPayload() {
    if (!mounted) return;
    final provider = context.read<DevotionalProvider>();
    _handlePendingNotification(provider);
  }

  bool _handlePendingNotification(DevotionalProvider provider) {
    final payload = DevotionalReminderService.instance.pendingDatePayload.value;
    if (payload == null || provider.entries.isEmpty) return false;

    DevotionalReminderService.instance.clearPendingPayload();
    final parsed = DateTime.tryParse(payload) ?? DateTime.now();
    _openReader(provider, parsed);
    return true;
  }

  Future<void> _maybeShowDailyPrompt(
    DevotionalProvider provider,
    ReminderProvider reminders,
  ) async {
    if (_promptChecked) return;
    _promptChecked = true;

    final today = provider.today;
    final now = DateTime.now();
    if (today == null || !reminders.shouldShowDailyPrompt(now)) return;

    await reminders.markPromptShown(now);
    if (!mounted) return;

    final openNow = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DailyStudyPromptSheet(devotional: today),
    );

    if (openNow == true && mounted) {
      _openReader(provider, today.date);
    }
  }

  void _loadAd() {
    _bannerAd = BannerAd(
      adUnitId: AdHelper.getAdUnitId,
      request: const AdRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _adLoaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          log('Banner ad failed to load: $error');
          ad.dispose();
          if (mounted) setState(() => _bannerAd = null);
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    DevotionalReminderService.instance.pendingDatePayload
        .removeListener(_onNotificationPayload);
    // The previous version never disposed the banner, leaking a native ad view
    // every time the screen was rebuilt.
    _bannerAd?.dispose();
    super.dispose();
  }

  void _openReader(DevotionalProvider provider, DateTime date) {
    if (provider.entries.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DevotionalPage(
          devotionals: provider.entries,
          // A real lookup, not `dayOfYear - 1`. The old arithmetic assumed the
          // list was complete and chronologically ordered, and silently opened
          // the wrong day whenever it was not.
          initialIndex: provider.nearestIndexFor(date),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DevotionalProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Young Mind Reflection'),
        actions: [
          IconButton(
            tooltip: 'Conference theme & foreword',
            icon: const Icon(Icons.description_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppForeward()),
              );
            },
          ),
          _YearSwitcher(provider: provider),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _body(provider)),
          // The ad sits in the layout and reserves its own height. Previously
          // it was an Align inside a Stack, so it covered the bottom of the
          // calendar and the primary button.
          if (_bannerAd != null && _adLoaded)
            SafeArea(
              top: false,
              child: SizedBox(
                width: _bannerAd!.size.width.toDouble(),
                height: _bannerAd!.size.height.toDouble(),
                child: AdWidget(ad: _bannerAd!),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body(DevotionalProvider provider) {
    if (provider.isLoading && provider.entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.hasFailed && provider.entries.isEmpty) {
      return _ErrorState(onRetry: () => provider.refresh());
    }

    if (provider.entries.isEmpty) {
      return _EmptyState(year: provider.selectedYear);
    }

    final today = provider.today;
    final DateTime? effectiveSelectedDay;
    if (_selectedDay != null && _selectedDay!.year == provider.selectedYear) {
      effectiveSelectedDay = _selectedDay;
    } else if (today != null && today.year == provider.selectedYear) {
      effectiveSelectedDay = today.date;
    } else if (provider.entries.isNotEmpty) {
      effectiveSelectedDay = provider.entries.first.date;
    } else {
      effectiveSelectedDay = null;
    }

    final effectiveFocusedDay = _focusedDay.year == provider.selectedYear
        ? _focusedDay
        : (effectiveSelectedDay ?? DateTime(provider.selectedYear, 1, 1));

    final selected =
        effectiveSelectedDay == null ? null : provider.forDate(effectiveSelectedDay);

    final hasReadToday = context.watch<ReminderProvider>().hasReadToday;

    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.all(Spacing.md),
        children: [
          if (today != null && today.year == provider.selectedYear) ...[
            _TodayCard(
              devotional: today,
              hasReadToday: hasReadToday,
              onTap: () => _openReader(provider, today.date),
            ),
            const SizedBox(height: Spacing.lg),
          ],

          _CalendarCard(
            year: provider.selectedYear,
            focusedDay: effectiveFocusedDay,
            selectedDay: effectiveSelectedDay,
            hasEntry: (day) => provider.forDate(day) != null,
            onDaySelected: (selected, focused) {
              setState(() {
                _selectedDay = selected;
                _focusedDay = focused;
              });
            },
            onPageChanged: (focused) => _focusedDay = focused,
          ),

          const SizedBox(height: Spacing.md),

          if (selected != null)
            _SelectedDayCard(
              devotional: selected,
              onOpen: () => _openReader(provider, selected.date),
            )
          else if (effectiveSelectedDay != null)
            _NoEntryNotice(date: effectiveSelectedDay),

          const SizedBox(height: Spacing.xl),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- year switcher

/// Switches between annual editions.
class _YearSwitcher extends StatelessWidget {
  const _YearSwitcher({required this.provider});

  final DevotionalProvider provider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final years = provider.availableYears;

    return PopupMenuButton<int>(
      tooltip: 'Choose year',
      initialValue: provider.selectedYear,
      // Discovering the full year list costs a query, so it is only made when
      // the user actually opens the switcher.
      onOpened: provider.loadAvailableYears,
      onSelected: provider.selectYear,
      itemBuilder: (_) => [
        for (final year in years)
          PopupMenuItem<int>(
            value: year,
            child: Row(
              children: [
                if (year == provider.selectedYear)
                  Icon(Icons.check, size: 18, color: theme.colorScheme.primary)
                else
                  const SizedBox(width: 18),
                const SizedBox(width: Spacing.xs),
                Text('$year'),
              ],
            ),
          ),
      ],
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: Spacing.xs),
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.xs,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.all(Radii.pill),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            Text(
              '${provider.selectedYear}',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(width: Spacing.xxs),
            Icon(
              Icons.expand_more,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- cards

/// The hero element: today's devotional, one tap away.
///
/// The old home screen opened on "Select a Date" with no content visible, so
/// reading today's devotional — the thing nearly every visit is for — took a
/// tap on the right calendar cell first.
class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.devotional,
    required this.hasReadToday,
    required this.onTap,
  });

  final Devotional devotional;
  final bool hasReadToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Semantics(
      button: true,
      label: 'Read today’s devotional: ${devotional.topic}',
      child: Material(
        color: cs.primaryContainer,
        borderRadius: Radii.cardShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      hasReadToday
                          ? Icons.check_circle_outline
                          : Icons.wb_sunny_outlined,
                      size: 16,
                      color: cs.onPrimaryContainer,
                    ),
                    const SizedBox(width: Spacing.xxs + 2),
                    Text(
                      hasReadToday ? 'TODAY · READ' : 'TODAY',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(color: cs.onPrimaryContainer),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.sm),
                Text(
                  devotional.topic,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(color: cs.onPrimaryContainer),
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  devotional.mediumFormattedDate,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onPrimaryContainer.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Row(
                  children: [
                    Text(
                      'Read now',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(color: cs.onPrimaryContainer),
                    ),
                    const SizedBox(width: Spacing.xxs),
                    Icon(
                      Icons.arrow_forward,
                      size: 18,
                      color: cs.onPrimaryContainer,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.year,
    required this.focusedDay,
    required this.selectedDay,
    required this.hasEntry,
    required this.onDaySelected,
    required this.onPageChanged,
  });

  final int year;
  final DateTime focusedDay;
  final DateTime? selectedDay;
  final bool Function(DateTime) hasEntry;
  final void Function(DateTime, DateTime) onDaySelected;
  final void Function(DateTime) onPageChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Keep the focused day inside the selected year, or table_calendar asserts.
    final first = DateTime(year, 1, 1);
    final last = DateTime(year, 12, 31);
    final focused = focusedDay.isBefore(first)
        ? first
        : focusedDay.isAfter(last)
            ? last
            : focusedDay;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
        child: TableCalendar<bool>(
          firstDay: first,
          lastDay: last,
          focusedDay: focused,
          availableGestures: AvailableGestures.horizontalSwipe,
          startingDayOfWeek: StartingDayOfWeek.sunday,
          calendarStyle: CalendarStyles.body(theme),
          headerStyle: CalendarStyles.header(theme),
          daysOfWeekStyle: CalendarStyles.daysOfWeek(theme),
          // Marks the days that actually have a devotional.
          eventLoader: (day) => hasEntry(day) ? const [true] : const [],
          selectedDayPredicate: (day) => isSameDay(selectedDay, day),
          onDaySelected: onDaySelected,
          onPageChanged: onPageChanged,
        ),
      ),
    );
  }
}

class _SelectedDayCard extends StatelessWidget {
  const _SelectedDayCard({required this.devotional, required this.onOpen});

  final Devotional devotional;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              devotional.mediumFormattedDate.toUpperCase(),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: Spacing.xs),
            Text(devotional.topic, style: theme.textTheme.titleMedium),
            if (devotional.scriptureRef.isNotEmpty) ...[
              const SizedBox(height: Spacing.xxs),
              Text(devotional.scriptureRef, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: Spacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onOpen,
                child: const Text('View devotional'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- states

class _NoEntryNotice extends StatelessWidget {
  const _NoEntryNotice({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: Radii.cardShape,
      ),
      child: Row(
        children: [
          Icon(
            Icons.event_busy_outlined,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              'No devotional for this day yet.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.year});

  final int year;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: Spacing.md),
            Text('Nothing for $year yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: Spacing.xs),
            Text(
              'Devotionals for this year have not been published.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: Spacing.md),
            Text(
              'Could not load devotionals',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: Spacing.xs),
            Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: Spacing.lg),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Calm, near-full-screen daily scripture prompt shown once a day when the
/// user opens the app before reading today's devotional.
class _DailyStudyPromptSheet extends StatelessWidget {
  const _DailyStudyPromptSheet({required this.devotional});

  final Devotional devotional;

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.xs,
          Spacing.lg,
          Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipOval(
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(3),
                    child: Image.asset(
                      'assets/app_logo.png',
                      width: 36,
                      height: 36,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_greeting · Daily Scripture'.toUpperCase(),
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        devotional.longFormattedDate,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.lg),
            Text(
              devotional.topic,
              style: theme.textTheme.headlineMedium,
            ),
            if (devotional.scriptureRef.isNotEmpty) ...[
              const SizedBox(height: Spacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: Spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: const BorderRadius.all(Radii.small),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      size: 16,
                      color: cs.secondary,
                    ),
                    const SizedBox(width: Spacing.xs),
                    Text(
                      devotional.scriptureRef,
                      style: theme.textTheme.labelLarge,
                    ),
                  ],
                ),
              ),
            ],
            if (devotional.memoryVerse != null &&
                devotional.memoryVerse!.isNotEmpty) ...[
              const SizedBox(height: Spacing.lg),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Spacing.md),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: Radii.cardShape,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '“${devotional.memoryVerse!}”',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: cs.onSecondaryContainer,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    if (devotional.memoryVerseRef != null) ...[
                      const SizedBox(height: Spacing.xs),
                      Text(
                        devotional.memoryVerseRef!,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: cs.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: Spacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.auto_stories_outlined),
                label: const Text('Read Today’s Devotional'),
              ),
            ),
            const SizedBox(height: Spacing.xs),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Remind me later'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
