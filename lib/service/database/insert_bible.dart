import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:youth_guide/service/database/bible_db.dart';

/// Inserts a Bible translation into SQLite once. Subsequent launches skip
/// immediately so startup stays fast and no duplicate verses are created.
Future<void> insertBibleFromJson(String jsonString, String version) async {
  final db = await BibleDatabase.database;

  final existing = await db.rawQuery(
    'SELECT 1 FROM verses WHERE version = ? LIMIT 1',
    [version],
  );
  if (existing.isNotEmpty) return;

  final data = jsonDecode(jsonString) as Map<String, dynamic>;
  final batch = db.batch();

  data.forEach((book, chapters) {
    (chapters as Map<String, dynamic>).forEach((chapter, verses) {
      (verses as Map<String, dynamic>).forEach((verse, text) {
        batch.insert(
          'verses',
          {
            'version': version,
            'book': book,
            'chapter': int.parse(chapter),
            'verse': int.parse(verse),
            'text': text,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      });
    });
  });

  await batch.commit(noResult: true);
}
