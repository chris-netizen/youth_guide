import 'package:flutter/material.dart';
import 'package:youth_guide/screens/bible/verses_screen.dart';
import 'package:youth_guide/service/database/bible_db.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

class ChapterScreen extends StatefulWidget {
  final String version;
  final String book;

  const ChapterScreen({super.key, required this.version, required this.book});

  @override
  State<ChapterScreen> createState() => _ChapterScreenState();
}

class _ChapterScreenState extends State<ChapterScreen> {
  late final ScrollController _scrollController;
  late final Future<List<int>> _chaptersFuture;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _chaptersFuture = _fetchChapters();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<List<int>> _fetchChapters() async {
    final db = await BibleDatabase.database;
    final results = await db.rawQuery(
      'SELECT DISTINCT chapter FROM verses WHERE version = ? AND book = ? ORDER BY chapter ASC',
      [widget.version, widget.book],
    );
    return results.map((e) => e['chapter'] as int).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(widget.book)),
      body: FutureBuilder<List<int>>(
        future: _chaptersFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final chapters = snapshot.data!;
          return SafeArea(
            top: false,
            child: Scrollbar(
              thumbVisibility: true,
              thickness: 6,
              radius: const Radius.circular(8),
              controller: _scrollController,
              child: GridView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(Spacing.md),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 84,
                  mainAxisSpacing: Spacing.sm,
                  crossAxisSpacing: Spacing.sm,
                  childAspectRatio: 1.25,
                ),
                itemCount: chapters.length,
                itemBuilder: (_, index) {
                  final chapter = chapters[index];
                  return Material(
                    color: cs.surfaceContainerHigh,
                    shape: RoundedRectangleBorder(
                      borderRadius: const BorderRadius.all(Radii.small),
                      side: BorderSide(color: cs.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => VersesScreen(
                              version: widget.version,
                              book: widget.book,
                              chapter: chapter,
                              chapters: chapters,
                            ),
                          ),
                        );
                      },
                      child: Center(
                        child: Text(
                          '$chapter',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
