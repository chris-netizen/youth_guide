import 'package:intl/intl.dart';

/// A single day's devotional.
///
/// This replaces the `Map<String, dynamic>` that used to be passed around.
/// Besides the obvious benefit of the compiler catching a mistyped key, it
/// removes two specific hazards the map version had:
///
///  * Keys with spaces in them (`'memory verse'`, `'wisdom shot'`) that could
///    only be reached by writing the string correctly every time.
///  * A date recovered by running a regular expression over the *debug string*
///    of a Firestore `Timestamp`. Parsing happens once, here, against a real
///    API, and a date that cannot be parsed is now a visible failure rather
///    than a silently null field.
class Devotional {
  const Devotional({
    required this.id,
    required this.date,
    required this.topic,
    required this.scriptureRef,
    required this.message,
    this.memoryVerse,
    this.memoryVerseRef,
    this.prayer,
    this.wisdomShot,
  });

  /// Stable identifier. For Supabase this is the row's uuid; for Firestore it
  /// is the document id.
  final String id;

  /// The calendar day this devotional belongs to, at local midnight.
  ///
  /// Always a date, never an instant: see [dateFromUtcComponents] for why that
  /// distinction matters when reading Firestore timestamps.
  final DateTime date;

  final String topic;

  /// The passage to read, e.g. `ACTS 4:8-13`. Called `text` in Firestore,
  /// which collided with both the Dart and Postgres meanings of that word.
  final String scriptureRef;

  /// The quoted words of the memory verse, without the trailing reference.
  final String? memoryVerse;

  /// The reference the memory verse came from, e.g. `ACTS 4:13`.
  final String? memoryVerseRef;

  final String message;
  final String? prayer;
  final String? wisdomShot;

  int get year => date.year;

  /// 1 on 1 January, 366 on 31 December of a leap year.
  int get dayOfYear => date.difference(DateTime(date.year, 1, 1)).inDays + 1;

  /// e.g. `Friday, 1st January 2027`.
  String get longFormattedDate {
    final day = date.day;
    final suffix = _ordinalSuffix(day);
    return '${DateFormat('EEEE').format(date)}, '
        '$day$suffix ${DateFormat('MMMM yyyy').format(date)}';
  }

  /// e.g. `Friday, 1st January` — the long form without the year, for places
  /// where the year is already on screen.
  String get mediumFormattedDate {
    final day = date.day;
    final suffix = _ordinalSuffix(day);
    return '${DateFormat('EEEE').format(date)}, '
        '$day$suffix ${DateFormat('MMMM').format(date)}';
  }

  static String _ordinalSuffix(int day) {
    if (day >= 11 && day <= 13) return 'th';
    switch (day % 10) {
      case 1:
        return 'st';
      case 2:
        return 'nd';
      case 3:
        return 'rd';
      default:
        return 'th';
    }
  }

  /// True when this devotional is for today.
  bool get isToday {
    final now = DateTime.now();
    return date.year == now.year && date.month == now.month && date.day == now.day;
  }

  /// Builds a date-only [DateTime] from an instant's **UTC** calendar fields.
  ///
  /// Devotional dates are calendar days, but Firestore stores them as instants.
  /// Reading such an instant with `toLocal()` shifts the day for any reader west
  /// of the authoring timezone — a devotional written as 1 January 00:00 UTC
  /// becomes 31 December for a reader in New York. Taking the UTC components
  /// keeps the day the editor typed, wherever it is read.
  static DateTime dateFromUtcComponents(DateTime instant) {
    final utc = instant.toUtc();
    return DateTime(utc.year, utc.month, utc.day);
  }

  /// Reads a row from Supabase (or any plain JSON source).
  ///
  /// Throws [FormatException] rather than returning a half-built object: a
  /// devotional with no date cannot be placed in a calendar, so failing here
  /// surfaces the problem at the boundary instead of as a null deep in the UI.
  factory Devotional.fromJson(Map<String, dynamic> json) {
    final rawDate = json['entry_date'];
    if (rawDate == null) {
      throw const FormatException('devotional row has no entry_date');
    }

    final DateTime parsed;
    if (rawDate is DateTime) {
      parsed = DateTime(rawDate.year, rawDate.month, rawDate.day);
    } else {
      // Postgres `date` arrives as 'YYYY-MM-DD', which DateTime.parse reads as
      // local midnight — correct for a date-only value.
      final asString = rawDate.toString();
      final maybe = DateTime.tryParse(asString);
      if (maybe == null) {
        throw FormatException('unreadable entry_date', asString);
      }
      parsed = DateTime(maybe.year, maybe.month, maybe.day);
    }

    return Devotional(
      id: json['id']?.toString() ?? '',
      date: parsed,
      topic: _str(json['topic']),
      scriptureRef: _str(json['scripture_ref']),
      memoryVerse: _nullableStr(json['memory_verse']),
      memoryVerseRef: _nullableStr(json['memory_verse_ref']),
      message: _str(json['message']),
      prayer: _nullableStr(json['prayer']),
      wisdomShot: _nullableStr(json['wisdom_shot']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'entry_date': DateFormat('yyyy-MM-dd').format(date),
        'topic': topic,
        'scripture_ref': scriptureRef,
        'memory_verse': memoryVerse,
        'memory_verse_ref': memoryVerseRef,
        'message': message,
        'prayer': prayer,
        'wisdom_shot': wisdomShot,
      };

  static String _str(Object? v) => v?.toString().trim() ?? '';

  static String? _nullableStr(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  Devotional copyWith({
    String? id,
    DateTime? date,
    String? topic,
    String? scriptureRef,
    String? memoryVerse,
    String? memoryVerseRef,
    String? message,
    String? prayer,
    String? wisdomShot,
  }) {
    return Devotional(
      id: id ?? this.id,
      date: date ?? this.date,
      topic: topic ?? this.topic,
      scriptureRef: scriptureRef ?? this.scriptureRef,
      memoryVerse: memoryVerse ?? this.memoryVerse,
      memoryVerseRef: memoryVerseRef ?? this.memoryVerseRef,
      message: message ?? this.message,
      prayer: prayer ?? this.prayer,
      wisdomShot: wisdomShot ?? this.wisdomShot,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Devotional &&
      other.id == id &&
      other.date == date &&
      other.topic == topic &&
      other.scriptureRef == scriptureRef &&
      other.memoryVerse == memoryVerse &&
      other.memoryVerseRef == memoryVerseRef &&
      other.message == message &&
      other.prayer == prayer &&
      other.wisdomShot == wisdomShot;

  @override
  int get hashCode => Object.hash(
        id,
        date,
        topic,
        scriptureRef,
        memoryVerse,
        memoryVerseRef,
        message,
        prayer,
        wisdomShot,
      );

  @override
  String toString() => 'Devotional(${DateFormat('yyyy-MM-dd').format(date)}, $topic)';
}

/// An annual edition. The management app switches between these to browse past
/// years; the reader app uses it to know which year it is showing.
class DevotionalYear {
  const DevotionalYear({
    required this.year,
    required this.title,
    this.annualTheme,
    this.watchword,
    this.foreword,
    this.forewordAuthor,
    this.entryCount = 0,
  });

  final int year;
  final String title;
  final String? annualTheme;
  final String? watchword;
  final String? foreword;
  final String? forewordAuthor;
  final int entryCount;

  /// 366 in a leap year, 365 otherwise — derived rather than assumed, because
  /// the source document for 2027 got this wrong.
  int get daysInYear =>
      DateTime(year, 12, 31).difference(DateTime(year, 1, 1)).inDays + 1;

  bool get isComplete => entryCount >= daysInYear;

  factory DevotionalYear.fromJson(Map<String, dynamic> json) => DevotionalYear(
        year: int.parse(json['year'].toString()),
        title: json['title']?.toString() ?? '',
        annualTheme: json['annual_theme']?.toString(),
        watchword: json['watchword']?.toString(),
        foreword: json['foreword']?.toString(),
        forewordAuthor: json['foreword_author']?.toString(),
        entryCount: int.tryParse(json['entry_count']?.toString() ?? '') ?? 0,
      );
}
