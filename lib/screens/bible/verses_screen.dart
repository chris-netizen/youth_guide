import 'package:flutter/material.dart';
import 'package:youth_guide/service/database/bible_db.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

class VersesScreen extends StatefulWidget {
  final String version;
  final String book;
  final int chapter;
  final List<int>? chapters;

  const VersesScreen({
    super.key,
    required this.version,
    required this.book,
    required this.chapter,
    this.chapters,
  });

  @override
  State<VersesScreen> createState() => _VersesScreenState();
}

class _VersesScreenState extends State<VersesScreen> {
  PageController? _pageController;
  List<int> _chapters = const [];
  late int _currentChapter;
  final Map<int, Future<List<Map<String, dynamic>>>> _verseFutures = {};

  @override
  void initState() {
    super.initState();
    _currentChapter = widget.chapter;
    if (widget.chapters != null && widget.chapters!.isNotEmpty) {
      _initChapters(widget.chapters!);
    } else {
      _loadChapters();
    }
  }

  void _initChapters(List<int> chapters) {
    _chapters = chapters;
    final idx = _chapters.indexOf(_currentChapter);
    _pageController = PageController(initialPage: idx >= 0 ? idx : 0);
  }

  Future<void> _loadChapters() async {
    final db = await BibleDatabase.database;
    final results = await db.rawQuery(
      'SELECT DISTINCT chapter FROM verses WHERE version = ? AND book = ? ORDER BY chapter ASC',
      [widget.version, widget.book],
    );
    if (!mounted) return;
    final list = results.map((e) => e['chapter'] as int).toList();
    setState(() {
      _initChapters(list.isNotEmpty ? list : [widget.chapter]);
    });
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _versesFor(int chapter) {
    return _verseFutures.putIfAbsent(chapter, () => _fetchVerses(chapter));
  }

  Future<List<Map<String, dynamic>>> _fetchVerses(int chapter) async {
    final db = await BibleDatabase.database;
    final verses = await db.query(
      'verses',
      where: 'version = ? AND book = ? AND chapter = ?',
      whereArgs: [widget.version, widget.book, chapter],
      orderBy: 'verse ASC',
    );

    final seen = <int>{};
    final uniqueVerses = <Map<String, dynamic>>[];

    for (final verse in verses) {
      final verseNumber = verse['verse'] as int;
      if (seen.add(verseNumber)) {
        uniqueVerses.add(verse);
      }
    }

    return uniqueVerses;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text('${widget.book} $_currentChapter')),
      body: _pageController == null
          ? const Center(child: CircularProgressIndicator())
          : PageView.builder(
              controller: _pageController,
              itemCount: _chapters.length,
              onPageChanged: (index) {
                setState(() => _currentChapter = _chapters[index]);
              },
              itemBuilder: (context, index) {
                final chapterNum = _chapters[index];
                return FutureBuilder<List<Map<String, dynamic>>>(
                  future: _versesFor(chapterNum),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final verses = snapshot.data!;
                    return SafeArea(
                      top: false,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          Spacing.md,
                          Spacing.md,
                          Spacing.md,
                          Spacing.xxl,
                        ),
                        itemCount: verses.length,
                        itemBuilder: (_, i) {
                          final v = verses[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: Spacing.sm),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: Layout.readingMeasure,
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: RichText(
                                    textAlign: TextAlign.start,
                                    text: TextSpan(
                                      style: theme.textTheme.bodyLarge,
                                      children: [
                                        TextSpan(
                                          text: '${v['verse']}  ',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: cs.secondary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        TextSpan(text: '${v['text']}'),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
