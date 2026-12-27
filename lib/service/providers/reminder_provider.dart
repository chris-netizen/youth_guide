import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/service/notifications/reminder_service.dart';

/// Persists daily reminder preferences (enabled, morning time, night time) and
/// tracks whether the user has read today's devotional so tonight's follow-up
/// reminder is cancelled automatically once they read.
class ReminderProvider extends ChangeNotifier {
  static const _enabledKey = 'daily_reminders_enabled';
  static const _morningHourKey = 'daily_reminder_morning_hour';
  static const _morningMinuteKey = 'daily_reminder_morning_minute';
  static const _eveningHourKey = 'daily_reminder_evening_hour';
  static const _eveningMinuteKey = 'daily_reminder_evening_minute';
  static const _lastReadDateKey = 'daily_devotional_last_read_date';
  static const _promptedDateKey = 'daily_devotional_prompted_date';

  static const TimeOfDay defaultMorning = TimeOfDay(hour: 6, minute: 30);
  static const TimeOfDay defaultEvening = TimeOfDay(hour: 20, minute: 30);

  bool _enabled = true;
  TimeOfDay _morningTime = defaultMorning;
  TimeOfDay _eveningTime = defaultEvening;
  String? _lastReadDate;
  String? _promptedDate;
  bool _permissionAsked = false;

  late final Future<void> loaded;

  ReminderProvider({DevotionalReminderService? service})
      : _service = service ?? DevotionalReminderService.instance {
    loaded = _loadFromPrefs();
  }

  final DevotionalReminderService _service;

  bool get enabled => _enabled;
  TimeOfDay get morningTime => _morningTime;
  TimeOfDay get eveningTime => _eveningTime;
  String? get lastReadDate => _lastReadDate;

  bool hasReadOn(DateTime date) =>
      _lastReadDate == DevotionalReminderService.dateKey(date);

  bool get hasReadToday => hasReadOn(DateTime.now());

  bool shouldShowDailyPrompt(DateTime now) {
    final key = DevotionalReminderService.dateKey(now);
    return _lastReadDate != key && _promptedDate != key;
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? true;
    _morningTime = TimeOfDay(
      hour: prefs.getInt(_morningHourKey) ?? defaultMorning.hour,
      minute: prefs.getInt(_morningMinuteKey) ?? defaultMorning.minute,
    );
    _eveningTime = TimeOfDay(
      hour: prefs.getInt(_eveningHourKey) ?? defaultEvening.hour,
      minute: prefs.getInt(_eveningMinuteKey) ?? defaultEvening.minute,
    );
    _lastReadDate = prefs.getString(_lastReadDateKey);
    _promptedDate = prefs.getString(_promptedDateKey);
    notifyListeners();
  }

  Future<void> markPromptShown(DateTime date) async {
    final key = DevotionalReminderService.dateKey(date);
    if (_promptedDate == key) return;
    _promptedDate = key;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_promptedDateKey, key);
  }

  /// Marks [date] as read. If [date] is today, immediately cancels tonight's
  /// scheduled follow-up notification so the reader isn't reminded again.
  Future<void> markDevotionalRead(DateTime date) async {
    final now = DateTime.now();
    final key = DevotionalReminderService.dateKey(date);
    final todayKey = DevotionalReminderService.dateKey(now);

    if (key != todayKey) return;
    if (_lastReadDate == todayKey) return;

    _lastReadDate = todayKey;
    _promptedDate = todayKey;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastReadDateKey, todayKey);
    await prefs.setString(_promptedDateKey, todayKey);
    await _service.cancelTodayReminders(now);
  }

  Future<void> setEnabled(
    bool value, {
    required Devotional? Function(DateTime date) devotionalForDate,
  }) async {
    await loaded;
    if (value) {
      final granted = await _service.requestPermission();
      if (!granted) {
        _enabled = false;
        notifyListeners();
        return;
      }
    }
    _enabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
    await syncNotifications(devotionalForDate: devotionalForDate);
  }

  Future<void> setMorningTime(
    TimeOfDay time, {
    required Devotional? Function(DateTime date) devotionalForDate,
  }) async {
    await loaded;
    _morningTime = time;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_morningHourKey, time.hour);
    await prefs.setInt(_morningMinuteKey, time.minute);
    await syncNotifications(devotionalForDate: devotionalForDate);
  }

  Future<void> setEveningTime(
    TimeOfDay time, {
    required Devotional? Function(DateTime date) devotionalForDate,
  }) async {
    await loaded;
    _eveningTime = time;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_eveningHourKey, time.hour);
    await prefs.setInt(_eveningMinuteKey, time.minute);
    await syncNotifications(devotionalForDate: devotionalForDate);
  }

  /// Requests permission once (if enabled) and schedules the rolling 21-day
  /// morning + evening-if-unread reminders using the loaded devotionals.
  Future<void> syncNotifications({
    required Devotional? Function(DateTime date) devotionalForDate,
    bool requestPermissionIfFirstRun = false,
  }) async {
    await loaded;
    if (_enabled && requestPermissionIfFirstRun && !_permissionAsked) {
      _permissionAsked = true;
      await _service.requestPermission();
    }
    await _service.syncSchedule(
      enabled: _enabled,
      morningTime: _morningTime,
      eveningTime: _eveningTime,
      lastReadDateKey: _lastReadDate,
      devotionalForDate: devotionalForDate,
    );
  }
}
