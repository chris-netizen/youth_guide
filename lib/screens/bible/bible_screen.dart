import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:youth_guide/screens/bible/chapter_screen.dart';
import 'package:youth_guide/service/database/bible_db.dart';
import 'package:youth_guide/service/providers/bible_provider.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

class BibleScreen extends StatefulWidget {
  const BibleScreen({super.key});

  @override
  State<BibleScreen> createState() => _BibleScreenState();
}

class _BibleScreenState extends State<BibleScreen> {
  static const List<String> _canonicalOrder = [
    'genesis',
    'exodus',
    'leviticus',
    'numbers',
    'deuteronomy',
    'joshua',
    'judges',
    'ruth',
    '1 samuel',
    '2 samuel',
    '1 kings',
    '2 kings',
    '1 chronicles',
    '2 chronicles',
    'ezra',
    'nehemiah',
    'esther',
    'job',
    'psalm',
    'proverbs',
    'ecclesiastes',
    'song of solomon',
    'isaiah',
    'jeremiah',
    'lamentations',
    'ezekiel',
    'daniel',
    'hosea',
    'joel',
    'amos',
    'obadiah',
    'jonah',
    'micah',
    'nahum',
    'habakkuk',
    'zephaniah',
    'haggai',
    'zechariah',
    'malachi',
    'matthew',
    'mark',
    'luke',
    'john',
    'acts',
    'romans',
    '1 corinthians',
    '2 corinthians',
    'galatians',
    'ephesians',
    'philippians',
    'colossians',
    '1 thessalonians',
    '2 thessalonians',
    '1 timothy',
    '2 timothy',
    'titus',
    'philemon',
    'hebrews',
    'james',
    '1 peter',
    '2 peter',
    '1 john',
    '2 john',
    '3 john',
    'jude',
    'revelation',
  ];

  static final Map<String, int> _canonicalRank = {
    for (var i = 0; i < _canonicalOrder.length; i++) _canonicalOrder[i]: i,
    'psalms': 18,
    'song of songs': 21,
  };

  final TextEditingController _searchController = TextEditingController();
  List<String> _allBooks = [];
  List<String> _filteredBooks = [];
  bool _isLoading = true;
  String? _loadedVersion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final version = context.watch<LocalBibleProvider>().selectedVersion;
    if (_loadedVersion != version) {
      _loadedVersion = version;
      _fetchBooks(version);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchBooks(String version) async {
    setState(() => _isLoading = true);
    final db = await BibleDatabase.database;
    final results = await db.rawQuery(
      'SELECT DISTINCT book FROM verses WHERE version = ?',
      [version],
    );
    if (!mounted) return;
    final books = results.map((e) => e['book'] as String).toList()
      ..sort((a, b) {
        final rankA = _canonicalRank[a.toLowerCase()] ?? 999;
        final rankB = _canonicalRank[b.toLowerCase()] ?? 999;
        if (rankA != rankB) return rankA.compareTo(rankB);
        return a.compareTo(b);
      });
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _allBooks = books;
      _filteredBooks = query.isEmpty
          ? List.from(books)
          : books.where((b) => b.toLowerCase().contains(query)).toList();
      _isLoading = false;
    });
  }

  void _filterBooks(String query) {
    final needle = query.trim().toLowerCase();
    setState(() {
      _filteredBooks = needle.isEmpty
          ? List.from(_allBooks)
          : _allBooks.where((b) => b.toLowerCase().contains(needle)).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final version = context.watch<LocalBibleProvider>().selectedVersion;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bible'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: Spacing.md),
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: Spacing.xxs + 2,
            ),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: const BorderRadius.all(Radii.pill),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Text(version.toUpperCase(), style: theme.textTheme.labelMedium),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.sm,
                    Spacing.md,
                    Spacing.xs,
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _filterBooks,
                    decoration: InputDecoration(
                      hintText: 'Search books…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _searchController.clear();
                                _filterBooks('');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                Expanded(
                  child: _filteredBooks.isEmpty
                      ? Center(
                          child: Text(
                            'No books found.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.xs,
                            vertical: Spacing.xs,
                          ),
                          itemCount: _filteredBooks.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final book = _filteredBooks[index];
                            return ListTile(
                              title: Text(book, style: theme.textTheme.titleMedium),
                              trailing: Icon(
                                Icons.chevron_right,
                                color: cs.onSurfaceVariant,
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChapterScreen(
                                      version: version,
                                      book: book,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
