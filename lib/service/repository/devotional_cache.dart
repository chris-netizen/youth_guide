import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youth_guide/model/devotional.dart';

/// Persistent local cache for published devotional content so the reader app
/// opens immediately and remains usable offline.
abstract class DevotionalCache {
  Future<List<Devotional>?> readYear(int year);
  Future<void> writeYear(int year, List<Devotional> entries);

  Future<List<int>?> readAvailableYears();
  Future<void> writeAvailableYears(List<int> years);

  Future<DevotionalYear?> readYearInfo(int year);
  Future<void> writeYearInfo(DevotionalYear info);
}

class SharedPrefsDevotionalCache implements DevotionalCache {
  static const _yearPrefix = 'devotional_cache_v1_year_';
  static const _infoPrefix = 'devotional_cache_v1_info_';
  static const _yearsKey = 'devotional_cache_v1_available_years';

  @override
  Future<List<Devotional>?> readYear(int year) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_yearPrefix$year');
      if (raw == null || raw.isEmpty) return null;

      final decoded = json.decode(raw);
      if (decoded is! List) return null;

      final out = <Devotional>[];
      for (final item in decoded) {
        if (item is Map) {
          try {
            out.add(Devotional.fromJson(Map<String, dynamic>.from(item)));
          } on FormatException {
            // Skip a single malformed cached row rather than losing the year.
          }
        }
      }
      return out.isEmpty ? null : out;
    } catch (e) {
      debugPrint('failed to read cached devotionals for $year: $e');
      return null;
    }
  }

  @override
  Future<void> writeYear(int year, List<Devotional> entries) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(entries.map((e) => e.toJson()).toList());
      await prefs.setString('$_yearPrefix$year', encoded);
    } catch (e) {
      debugPrint('failed to cache devotionals for $year: $e');
    }
  }

  @override
  Future<List<int>?> readAvailableYears() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_yearsKey);
      if (raw == null || raw.isEmpty) return null;
      final years = raw.map(int.tryParse).whereType<int>().toList()
        ..sort((a, b) => b.compareTo(a));
      return years.isEmpty ? null : years;
    } catch (e) {
      debugPrint('failed to read cached years: $e');
      return null;
    }
  }

  @override
  Future<void> writeAvailableYears(List<int> years) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _yearsKey,
        years.map((y) => y.toString()).toList(),
      );
    } catch (e) {
      debugPrint('failed to cache available years: $e');
    }
  }

  @override
  Future<DevotionalYear?> readYearInfo(int year) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_infoPrefix$year');
      if (raw == null || raw.isEmpty) return null;
      final decoded = json.decode(raw);
      if (decoded is! Map) return null;
      return DevotionalYear.fromJson(Map<String, dynamic>.from(decoded));
    } catch (e) {
      debugPrint('failed to read cached year info for $year: $e');
      return null;
    }
  }

  @override
  Future<void> writeYearInfo(DevotionalYear info) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_infoPrefix${info.year}',
        json.encode({
          'year': info.year,
          'title': info.title,
          'annual_theme': info.annualTheme,
          'watchword': info.watchword,
          'foreword': info.foreword,
          'foreword_author': info.forewordAuthor,
          'entry_count': info.entryCount,
        }),
      );
    } catch (e) {
      debugPrint('failed to cache year info for ${info.year}: $e');
    }
  }
}
