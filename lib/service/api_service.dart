import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:youth_guide/service/database/bible_db.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<List<Map<String, dynamic>>> getCollection(String collection) async {
    try {
      QuerySnapshot querySnapshot =
          await _firestore.collection(collection).get();

      return querySnapshot.docs
          .map((doc) => doc.data() as Map<String, dynamic>)
          .toList();
    } catch (e) {
      if (kDebugMode) {
        print('Error getting collection: $e');
      }
      rethrow;
    }
  }
}

class BibleService {
  Future<List<Map<String, dynamic>>> getChapter(
    String version,
    String book,
    int chapter,
  ) async {
    final db = await BibleDatabase.database;
    return db.query(
      'verses',
      where: 'version = ? AND book = ? AND chapter = ?',
      whereArgs: [version, book, chapter],
      orderBy: 'verse ASC',
    );
  }

  Future<List<Map<String, dynamic>>> getVerseFromReference(
    String reference, {
    String version = 'kjv',
  }) =>
      getPassage(reference, version: version);

  /// Resolves a scripture reference to the verses it names in [version].
  ///
  /// Handles a single verse (`ACTS 4:13`) and a range (`ACTS 4:8-13`), and
  /// returns an empty list when the reference cannot be understood.
  Future<List<Map<String, dynamic>>> getPassage(
    String reference, {
    String version = 'kjv',
  }) async {
    final parsed = ScriptureReference.tryParse(reference);
    if (parsed == null) return const [];

    final db = await BibleDatabase.database;

    // Filter by the reader's selected Bible version and deduplicate by verse
    // number so each verse appears exactly once.
    final rows = await db.query(
      'verses',
      where: 'version = ? AND book LIKE ? AND chapter = ? AND verse BETWEEN ? AND ?',
      whereArgs: [
        version,
        parsed.book,
        parsed.chapter,
        parsed.firstVerse,
        parsed.lastVerse,
      ],
      orderBy: 'verse ASC',
    );

    final seen = <int>{};
    final unique = <Map<String, dynamic>>[];
    for (final row in rows) {
      final verseNum = row['verse'] as int?;
      if (verseNum == null || seen.add(verseNum)) {
        unique.add(row);
      }
    }
    return unique;
  }
}

/// A parsed scripture reference.
class ScriptureReference {
  const ScriptureReference({
    required this.book,
    required this.chapter,
    required this.firstVerse,
    required this.lastVerse,
  });

  final String book;
  final int chapter;
  final int firstVerse;

  /// Equal to [firstVerse] for a single-verse reference.
  final int lastVerse;

  bool get isRange => lastVerse > firstVerse;

  /// Parses `ACTS 4:13`, `ACTS 4:8-13`, `1 JOHN 2:1`, `DAN. 34:9`.
  ///
  /// Returns null rather than guessing. A reference the app cannot resolve
  /// should show nothing, not an arbitrary verse.
  static ScriptureReference? tryParse(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    if (text.isEmpty) return null;

    final match = RegExp(
      r'^([1-3]?\s*[A-Za-z][A-Za-z\s.]*?)\.?\s*'  // book, optional leading numeral
      r'(\d+)\s*:\s*'                              // chapter
      r'(\d+)'                                     // first verse
      r'(?:\s*[-–]\s*(\d+))?',                // optional end of range
    ).firstMatch(text);

    if (match == null) return null;

    final book = match.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
    final chapter = int.tryParse(match.group(2)!);
    final first = int.tryParse(match.group(3)!);
    if (book.isEmpty || chapter == null || first == null) return null;

    final last = int.tryParse(match.group(4) ?? '') ?? first;

    return ScriptureReference(
      book: book,
      chapter: chapter,
      firstVerse: first,
      // A backwards range ('4:13-8') is treated as the single verse it starts
      // at rather than returning nothing.
      lastVerse: last < first ? first : last,
    );
  }

  @override
  String toString() =>
      isRange ? '$book $chapter:$firstVerse-$lastVerse' : '$book $chapter:$firstVerse';
}
