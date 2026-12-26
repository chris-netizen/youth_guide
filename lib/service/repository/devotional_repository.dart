import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:youth_guide/model/devotional.dart';

/// Where devotional content comes from.
///
/// Having an interface here is not architecture for its own sake: it is what
/// lets the app move from Firestore to Postgres without the screens noticing.
/// Both implementations below return the same typed objects.
abstract class DevotionalRepository {
  /// Every devotional for [year], in date order.
  Future<List<Devotional>> fetchYear(int year);

  /// The years that have published content, newest first.
  Future<List<int>> fetchAvailableYears();

  /// Edition metadata (title, annual theme, foreword) for [year], if published.
  Future<DevotionalYear?> fetchYearInfo(int year) async => null;
}

// ---------------------------------------------------------------- Firestore

/// Reads the existing `devotional` collection.
///
/// Kept so the app keeps working before and during the migration. Two things it
/// fixes versus the previous inline queries:
///
///  * It orders by date. The old code indexed a list by day-of-year while
///    fetching with no `orderBy`, so it relied on Firestore returning documents
///    in an order it never promised.
///  * It converts timestamps through `Timestamp.toDate()` instead of regexing
///    `Timestamp.toString()`.
class FirestoreDevotionalRepository implements DevotionalRepository {
  FirestoreDevotionalRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Future<List<Devotional>> fetchYear(int year) async {
    final snapshot =
        await _firestore.collection('devotional').orderBy('date').get();

    final out = <Devotional>[];
    for (final doc in snapshot.docs) {
      final parsed = _tryParse(doc.id, doc.data());
      if (parsed != null && parsed.year == year) out.add(parsed);
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  @override
  Future<List<int>> fetchAvailableYears() async {
    final snapshot = await _firestore.collection('devotional').get();
    final years = <int>{};
    for (final doc in snapshot.docs) {
      final parsed = _tryParse(doc.id, doc.data());
      if (parsed != null) years.add(parsed.year);
    }
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  @override
  Future<DevotionalYear?> fetchYearInfo(int year) async => null;

  /// Maps one Firestore document, returning null if it cannot be read.
  ///
  /// A single malformed document should cost one day of content, not the whole
  /// year — the previous code would have thrown and shown an error screen.
  Devotional? _tryParse(String id, Map<String, dynamic> data) {
    final date = _readDate(data['date']);
    if (date == null) {
      debugPrint('devotional $id: unreadable date ${data['date']}');
      return null;
    }

    final rawVerse = data['memory verse']?.toString().trim();
    final split = _splitMemoryVerse(rawVerse);

    return Devotional(
      id: id,
      date: date,
      topic: data['topic']?.toString().trim() ?? '',
      scriptureRef: data['text']?.toString().trim() ?? '',
      memoryVerse: split.$1,
      memoryVerseRef: split.$2,
      message: data['message']?.toString().trim() ?? '',
      prayer: data['prayer']?.toString().trim(),
      wisdomShot: data['wisdom shot']?.toString().trim(),
    );
  }

  static DateTime? _readDate(Object? raw) {
    if (raw == null) return null;
    if (raw is Timestamp) {
      return Devotional.dateFromUtcComponents(raw.toDate());
    }
    if (raw is DateTime) {
      return Devotional.dateFromUtcComponents(raw);
    }
    if (raw is int) {
      return Devotional.dateFromUtcComponents(
        DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true),
      );
    }
    final parsed = DateTime.tryParse(raw.toString());
    return parsed == null ? null : Devotional.dateFromUtcComponents(parsed);
  }

  /// Separates the quoted words of a memory verse from its trailing reference.
  ///
  /// Firestore stores them in one field, e.g.
  ///   `ACTS 4:13 "When they saw the courage of Peter and John..."`
  /// Returns (quotedWords, reference).
  static (String?, String?) _splitMemoryVerse(String? raw) {
    if (raw == null || raw.isEmpty) return (null, null);

    // A reference is a book name (possibly numbered, possibly abbreviated with
    // a dot) followed by chapter:verse.
    final refPattern = RegExp(
      r'((?:[1-3]\s*)?[A-Za-z]+\.?\s*\d+\s*:\s*\d+(?:\s*-\s*\d+)?)',
    );
    final match = refPattern.firstMatch(raw);
    if (match == null) return (raw, null);

    final reference = match.group(1)!.trim();
    final words = raw.replaceFirst(match.group(1)!, '').trim();
    final cleaned = words.replaceAll(RegExp(r'^[\s"“”\-–—]+'), '').trim();

    return (cleaned.isEmpty ? null : cleaned, reference);
  }
}

// ---------------------------------------------------------------- Supabase

/// Reads from the Postgres schema in `supabase/migrations`.
///
/// Queries the `published_devotional` view rather than the `devotional` table,
/// so unpublished content is unreachable from the reader app even if the
/// shipped anon key is extracted from the APK.
class SupabaseDevotionalRepository implements DevotionalRepository {
  SupabaseDevotionalRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const _view = 'published_devotional';
  static const _yearsTable = 'devotional_year';

  @override
  Future<List<Devotional>> fetchYear(int year) async {
    final rows = await _client
        .from(_view)
        .select()
        .eq('year', year)
        .order('entry_date', ascending: true);

    final out = <Devotional>[];
    for (final row in rows) {
      try {
        out.add(Devotional.fromJson(Map<String, dynamic>.from(row as Map)));
      } on FormatException catch (e) {
        debugPrint('skipping unreadable devotional row: $e');
      }
    }
    return out;
  }

  @override
  Future<List<int>> fetchAvailableYears() async {
    final rows = await _client
        .from(_yearsTable)
        .select('year')
        .eq('status', 'published')
        .order('year', ascending: false);

    final years = <int>{};
    for (final row in rows) {
      final v = int.tryParse((row as Map)['year'].toString());
      if (v != null) years.add(v);
    }
    return years.toList()..sort((a, b) => b.compareTo(a));
  }

  @override
  Future<DevotionalYear?> fetchYearInfo(int year) async {
    final row = await _client
        .from(_yearsTable)
        .select('year, title, annual_theme, watchword, foreword, foreword_author')
        .eq('year', year)
        .eq('status', 'published')
        .maybeSingle();
    if (row == null) return null;
    return DevotionalYear.fromJson(Map<String, dynamic>.from(row));
  }
}
