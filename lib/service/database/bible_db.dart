import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class BibleDatabase {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    final path = join(await getDatabasesPath(), 'bible.db');
    _db = await openDatabase(
      path,
      version: 2,
      onCreate: _createDb,
      onUpgrade: _upgradeDb,
    );
    return _db!;
  }

  static Future<void> _createDb(Database db, int version) async {
    await db.execute('''
      CREATE TABLE verses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        version TEXT NOT NULL,
        book TEXT NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL,
        text TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX verses_unique_idx
      ON verses (version, book, chapter, verse)
    ''');
  }

  /// Cleans out duplicate verses left by earlier launches (which re-inserted
  /// all four Bible JSONs on every app start) and enforces uniqueness going
  /// forward.
  static Future<void> _upgradeDb(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute('''
        DELETE FROM verses
        WHERE id NOT IN (
          SELECT MIN(id)
          FROM verses
          GROUP BY version, book, chapter, verse
        )
      ''');
      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS verses_unique_idx
        ON verses (version, book, chapter, verse)
      ''');
    }
  }
}
