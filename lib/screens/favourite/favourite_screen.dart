import 'dart:convert';


import 'package:flutter/material.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/model/favourite.dart';
import 'package:youth_guide/screens/devotion/devotional_page.dart';
import 'package:youth_guide/service/database/sqldb.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

/// Saved devotionals.
///
/// Note: nothing in the app currently calls `DatabaseHelper.insertFavorite`, so
/// this list is always empty in practice. The table, the model and the read
/// path all exist — only the "save this devotional" control was never added, so
/// the feature is finished apart from its entry point.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final DatabaseHelper _databaseHelper = DatabaseHelper();
  late Future<List<FavoriteDevotional>> _favorites;

  @override
  void initState() {
    super.initState();
    _favorites = _databaseHelper.getFavorites();
  }

  void _reload() {
    setState(() => _favorites = _databaseHelper.getFavorites());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved devotionals')),
      body: FutureBuilder<List<FavoriteDevotional>>(
        future: _favorites,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final favorites = snapshot.data ?? const <FavoriteDevotional>[];
          if (favorites.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.bookmark_border,
                      size: 48,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: Spacing.md),
                    Text(
                      'Nothing saved yet',
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(Spacing.md),
            itemCount: favorites.length,
            separatorBuilder: (_, _) => const SizedBox(height: Spacing.sm),
            itemBuilder: (context, index) {
              final favorite = favorites[index];
              final devotional = _decode(favorite);

              if (devotional == null) {
                return Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.error_outline,
                      color: theme.colorScheme.error,
                    ),
                    title: const Text('This saved devotional is unreadable'),
                    subtitle: Text(favorite.date),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await _databaseHelper.removeFavorite(favorite.date);
                        _reload();
                      },
                    ),
                  ),
                );
              }

              return Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  title: Text(devotional.topic),
                  subtitle: Text(devotional.mediumFormattedDate),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DevotionalPage(
                        devotionals: [devotional],
                        // Always 0. The old screen passed the list index into a
                        // one-element list, which threw a RangeError for every
                        // row except the first.
                        initialIndex: 0,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Reads a stored devotional, tolerating both the current shape and the
  /// Firestore-shaped JSON written by earlier versions of the app.
  Devotional? _decode(FavoriteDevotional favorite) {
    try {
      final raw = json.decode(favorite.devotionalContent);
      if (raw is! Map) return null;
      final map = Map<String, dynamic>.from(raw);

      // Current shape.
      if (map.containsKey('entry_date')) return Devotional.fromJson(map);

      // Legacy shape: Firestore keys, with the date stored either as an ISO
      // string or as a hand-built {seconds, nanoseconds} map.
      return Devotional(
        id: favorite.id?.toString() ?? '',
        date: _legacyDate(map['date']) ?? DateTime.now(),
        topic: map['topic']?.toString() ?? '',
        scriptureRef: map['text']?.toString() ?? '',
        memoryVerse: map['memory verse']?.toString(),
        message: map['message']?.toString() ?? '',
        prayer: map['prayer']?.toString(),
        wisdomShot: map['wisdom shot']?.toString(),
      );
    } catch (e) {
      debugPrint('unreadable favourite ${favorite.id}: $e');
      return null;
    }
  }

  static DateTime? _legacyDate(Object? raw) {
    if (raw == null) return null;
    if (raw is Map && raw['seconds'] != null) {
      final seconds = int.tryParse(raw['seconds'].toString());
      if (seconds == null) return null;
      return Devotional.dateFromUtcComponents(
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
      );
    }
    final parsed = DateTime.tryParse(raw.toString());
    return parsed == null ? null : Devotional.dateFromUtcComponents(parsed);
  }
}
