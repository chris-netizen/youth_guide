import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:youth_guide/model/devotional.dart';

/// Pure scheduling descriptor used both by [DevotionalReminderService] and
/// unit tests to verify the "morning + evening only if unread (max twice)" rule.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.scheduledAt,
    required this.isEvening,
    required this.title,
    required this.shortBody,
    required this.bigText,
    required this.payload,
  });

  final int id;
  final DateTime scheduledAt;
  final bool isEvening;
  final String title;
  final String shortBody;
  final String bigText;
  final String payload;
}

/// Manages Play-Store-safe, prominent daily scripture reminders:
///
/// - One rich expanded notification every morning (default 6:30 AM).
/// - One gentle evening follow-up (default 8:30 PM) ONLY if today's devotional
///   has not been opened yet — strictly at most twice per day.
/// - Opening today's devotional cancels tonight's scheduled follow-up right away.
/// - Uses `AndroidScheduleMode.inexactAllowWhileIdle` (no restricted
///   `SCHEDULE_EXACT_ALARM` or `USE_FULL_SCREEN_INTENT` permissions needed).
class DevotionalReminderService {
  DevotionalReminderService._();

  static final DevotionalReminderService instance = DevotionalReminderService._();

  static const String _channelId = 'daily_devotional_reminders_v1';
  static const String _channelName = 'Daily Devotional Reminders';
  static const String _channelDesc =
      'Morning scripture study reminder and an optional evening follow-up if unread.';

  /// Number of days scheduled ahead on each refresh (21 days = up to 42 alarms,
  /// safely below iOS's 64-notification cap and Android's 500-alarm cap).
  static const int horizonDays = 21;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Fires with `'YYYY-MM-DD'` whenever the user taps a reminder notification
  /// (whether from cold launch, background, or foreground).
  final ValueNotifier<String?> pendingDatePayload = ValueNotifier<String?>(null);

  bool _initialized = false;

  static String dateKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  /// Deterministic notification IDs per calendar date (month/day).
  static int morningIdFor(DateTime date) =>
      100000 + (date.month * 100 + date.day) * 2;

  static int eveningIdFor(DateTime date) =>
      100000 + (date.month * 100 + date.day) * 2 + 1;

  Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _handleResponse,
    );

    // Check if the app was launched directly from a notification tap.
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails != null &&
        launchDetails.didNotificationLaunchApp &&
        launchDetails.notificationResponse != null) {
      _handleResponse(launchDetails.notificationResponse!);
    }

    _initialized = true;
  }

  void _handleResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.startsWith('devotional:')) {
      pendingDatePayload.value = payload.substring('devotional:'.length);
    }
  }

  void clearPendingPayload() {
    pendingDatePayload.value = null;
  }

  /// Requests OS notification permission on Android 13+ and iOS.
  Future<bool> requestPermission() async {
    if (!_initialized) await initialize();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? true;
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return true;
  }

  /// Builds the exact list of upcoming reminders (pure, unit-testable).
  static List<PlannedReminder> buildSchedule({
    required DateTime now,
    required TimeOfDay morningTime,
    required TimeOfDay eveningTime,
    required String? lastReadDateKey,
    required Devotional? Function(DateTime date) devotionalForDate,
    int days = horizonDays,
  }) {
    final out = <PlannedReminder>[];
    final today = DateTime(now.year, now.month, now.day);

    for (var offset = 0; offset < days; offset++) {
      final day = today.add(Duration(days: offset));
      final key = dateKey(day);
      final devotional = devotionalForDate(day);
      final alreadyRead = lastReadDateKey == key;

      final morningAt = DateTime(
        day.year,
        day.month,
        day.day,
        morningTime.hour,
        morningTime.minute,
      );

      if (morningAt.isAfter(now) && !alreadyRead) {
        final copy = _copyFor(devotional, isEvening: false);
        out.add(
          PlannedReminder(
            id: morningIdFor(day),
            scheduledAt: morningAt,
            isEvening: false,
            title: copy.title,
            shortBody: copy.shortBody,
            bigText: copy.bigText,
            payload: 'devotional:$key',
          ),
        );
      }

      final eveningAt = DateTime(
        day.year,
        day.month,
        day.day,
        eveningTime.hour,
        eveningTime.minute,
      );

      // Evening follow-up fires ONLY if that day hasn't been read yet and is
      // strictly after the morning slot (so we never exceed 2 reminders/day).
      if (eveningAt.isAfter(now) &&
          eveningAt.isAfter(morningAt) &&
          !alreadyRead) {
        final copy = _copyFor(devotional, isEvening: true);
        out.add(
          PlannedReminder(
            id: eveningIdFor(day),
            scheduledAt: eveningAt,
            isEvening: true,
            title: copy.title,
            shortBody: copy.shortBody,
            bigText: copy.bigText,
            payload: 'devotional:$key',
          ),
        );
      }
    }

    return out;
  }

  static ({String title, String shortBody, String bigText}) _copyFor(
    Devotional? d, {
    required bool isEvening,
  }) {
    if (d == null) {
      if (isEvening) {
        return (
          title: 'Evening Scripture Reminder',
          shortBody: 'Take a few quiet minutes for today’s devotional.',
          bigText:
              'You haven’t opened today’s Young Mind Reflection yet.\n\n'
              'Spend a few peaceful minutes studying God’s Word before the day ends.',
        );
      }
      return (
        title: 'Good Morning · Young Mind Reflection',
        shortBody: 'Start your day with today’s scripture study.',
        bigText:
            'Your daily devotional is ready.\n\n'
            'Open Young Mind Reflection to read today’s scripture passage, reflection, and prayer.',
      );
    }

    final verseLine = (d.memoryVerse != null && d.memoryVerse!.isNotEmpty)
        ? '\n\n“${d.memoryVerse!}”'
            '${d.memoryVerseRef != null ? ' — ${d.memoryVerseRef!}' : ''}'
        : '';

    if (isEvening) {
      return (
        title: 'Don’t miss today’s reflection: ${d.topic}',
        shortBody: 'Reading: ${d.scriptureRef} · Tap to read before bedtime.',
        bigText:
            'Today’s Reading: ${d.scriptureRef}$verseLine\n\n'
            'Take 3 quiet minutes with God before the day ends.',
      );
    }

    return (
      title: 'Today’s Devotional: ${d.topic}',
      shortBody: 'Reading: ${d.scriptureRef} · Start your morning in the Word.',
      bigText:
          'Today’s Reading: ${d.scriptureRef}$verseLine\n\n'
          'Tap to read today’s message and prayer.',
    );
  }

  NotificationDetails _detailsFor(PlannedReminder item) {
    final bigTextStyle = BigTextStyleInformation(
      item.bigText,
      contentTitle: item.title,
      summaryText: item.isEvening
          ? 'Evening Follow-Up · Young Mind Reflection'
          : 'Morning Scripture Study · Young Mind Reflection',
    );

    final android = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.max,
      priority: Priority.max,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.reminder,
      styleInformation: bigTextStyle,
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
      color: const Color(0xFF2F366B),
      ticker: item.title,
      autoCancel: true,
    );

    const ios = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    return NotificationDetails(android: android, iOS: ios);
  }

  /// Cancels any previous schedule and schedules the rolling 21-day window.
  Future<void> syncSchedule({
    required bool enabled,
    required TimeOfDay morningTime,
    required TimeOfDay eveningTime,
    required String? lastReadDateKey,
    required Devotional? Function(DateTime date) devotionalForDate,
  }) async {
    try {
      if (!_initialized) await initialize();
      await _plugin.cancelAll();
      if (!enabled) return;

      final items = buildSchedule(
        now: DateTime.now(),
        morningTime: morningTime,
        eveningTime: eveningTime,
        lastReadDateKey: lastReadDateKey,
        devotionalForDate: devotionalForDate,
      );

      for (final item in items) {
        final scheduledUtc =
            tz.TZDateTime.from(item.scheduledAt.toUtc(), tz.UTC);
        await _plugin.zonedSchedule(
          item.id,
          item.title,
          item.shortBody,
          scheduledUtc,
          _detailsFor(item),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: item.payload,
        );
      }
    } catch (e) {
      debugPrint('failed to sync devotional reminders: $e');
    }
  }

  /// Cancels today's remaining reminders (including tonight's evening follow-up)
  /// immediately once the user opens today's devotional.
  Future<void> cancelTodayReminders(DateTime today) async {
    try {
      if (!_initialized) await initialize();
      await _plugin.cancel(morningIdFor(today));
      await _plugin.cancel(eveningIdFor(today));
    } catch (e) {
      debugPrint('failed to cancel today reminders: $e');
    }
  }

  /// Sends an immediate preview notification so the user can test how the
  /// prominent heads-up & expanded reminder looks on their device.
  Future<void> showTestNotification(Devotional? todayDevotional) async {
    if (!_initialized) await initialize();
    await requestPermission();

    final now = DateTime.now();
    final copy = _copyFor(todayDevotional, isEvening: false);
    final item = PlannedReminder(
      id: 999999,
      scheduledAt: now,
      isEvening: false,
      title: copy.title,
      shortBody: copy.shortBody,
      bigText: copy.bigText,
      payload: 'devotional:${dateKey(now)}',
    );

    await _plugin.show(
      item.id,
      item.title,
      item.shortBody,
      _detailsFor(item),
      payload: item.payload,
    );
  }
}
