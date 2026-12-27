import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/model/journal.dart';
import 'package:youth_guide/screens/devotion/devotional_content.dart';
import 'package:youth_guide/screens/journal/journal_screen.dart';
import 'package:youth_guide/service/api_service.dart';
import 'package:youth_guide/service/database/sqldb.dart';
import 'package:youth_guide/service/providers/bible_provider.dart';
import 'package:youth_guide/service/providers/reminder_provider.dart';
import 'package:youth_guide/service/providers/tts_provider.dart';
import 'package:youth_guide/utils.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';
import 'package:youth_guide/utils/functions.dart';

/// The reader: one devotional per page, swipeable through the year.
class DevotionalPage extends StatefulWidget {
  const DevotionalPage({
    super.key,
    required this.devotionals,
    required this.initialIndex,
  });

  final List<Devotional> devotionals;
  final int initialIndex;

  @override
  State<DevotionalPage> createState() => _DevotionalPageState();
}

class _DevotionalPageState extends State<DevotionalPage> {
  late final PageController _pageController;
  late int _currentIndex;

  final DatabaseHelper _databaseHelper = DatabaseHelper();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.devotionals.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _recordRead(_current.date);
    });
  }

  void _recordRead(DateTime date) {
    try {
      context.read<ReminderProvider>().markDevotionalRead(date);
    } catch (_) {
      // Safe when rendered in isolated widget tests without ReminderProvider.
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Devotional get _current => widget.devotionals[_currentIndex];

  // ---------------------------------------------------------------- actions

  /// The text handed to the speech engine, in reading order.
  List<String> _speechSegments(Devotional d) => [
        d.longFormattedDate,
        'Topic', d.topic,
        'Today’s reading', d.scriptureRef,
        if (d.memoryVerse != null) ...['Memory verse', d.memoryVerse!],
        'Message', d.message,
        if (d.wisdomShot != null) ...['Wisdom shot', d.wisdomShot!],
        if (d.prayer != null) ...['Prayer', d.prayer!],
      ];

  void _toggleSpeech() {
    final tts = context.read<TtsProvider>();
    tts.setTexts(_speechSegments(_current));
    togglePlayPause(tts);
  }

  void _share() {
    final d = _current;
    Share.share(
      shareDevotion(
        year: d.date.year,
        date: d.longFormattedDate,
        topic: d.topic,
        text: d.scriptureRef,
        memoryVerse: [d.memoryVerse, d.memoryVerseRef]
            .whereType<String>()
            .join(' — '),
        message: d.message,
        wisdomShot: d.wisdomShot ?? '',
        prayer: d.prayer ?? '',
      ),
    );
  }

  /// Opens a reference from the bundled Bible in a sheet.
  Future<void> _openPassage(String? reference) async {
    final parsed = ScriptureReference.tryParse(reference);
    if (parsed == null) return;

    final version = context.read<LocalBibleProvider>().selectedVersion;
    final verses = await BibleService().getPassage(
      reference!,
      version: version,
    );
    if (!mounted) return;

    if (verses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not find $reference in the Bible.')),
      );
      return;
    }

    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        top: false,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          maxChildSize: 0.9,
          builder: (_, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              0,
              Spacing.md,
              Spacing.xl,
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      parsed.toString(),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    version.toUpperCase(),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              for (final v in verses)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodyLarge,
                      children: [
                        // Verse numbers set small and raised, the way a printed
                        // Bible does it, so they guide without interrupting.
                        TextSpan(
                          text: '${v['verse']}  ',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(text: '${v['text']}'),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openJournalDialog() async {
    final controller = TextEditingController();
    final d = _current;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);

        return AlertDialog(
          title: const Text('Personal reflection'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(d.topic, style: theme.textTheme.titleMedium),
              const SizedBox(height: Spacing.md),
              TextField(
                controller: controller,
                maxLines: 5,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Write your thoughts and reflections…',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (saved != true || controller.text.trim().isEmpty) return;

    await _databaseHelper.insertEntry(
      JournalEntry(
        date: d.longFormattedDate,
        devotionalTopic: d.topic,
        // The devotional is now a real object, so serialising it is one call.
        // The old code hand-patched a Firestore Timestamp out of a copied map
        // with a regular expression before it could be encoded.
        devotionalContent: json.encode(d.toJson()),
        reflection: controller.text.trim(),
      ),
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reflection saved.')),
    );
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final isSpeaking =
        context.watch<TtsProvider>().state == TtsState.playing;

    return Scaffold(
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.devotionals.length,
        onPageChanged: (index) {
          context.read<TtsProvider>().stop();
          setState(() => _currentIndex = index);
          _recordRead(widget.devotionals[index].date);
        },
        itemBuilder: (context, index) {
          // `index`, not `_currentIndex`. The old builder read the current page
          // index here, so while a swipe was in flight the incoming page
          // rendered the previous day's date and memory verse.
          final devotional = widget.devotionals[index];

          return DevotionalContent(
            devotional: devotional,
            isSpeaking: isSpeaking && index == _currentIndex,
            onToggleSpeech: _toggleSpeech,
            onShare: _share,
            onOpenJournal: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const JournalListScreen()),
            ),
            onOpenScripture: () => _openPassage(devotional.scriptureRef),
            onOpenMemoryVerse: () => _openPassage(devotional.memoryVerseRef),
            dayPosition: index + 1,
            dayTotal: widget.devotionals.length,
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openJournalDialog,
        tooltip: 'Write a reflection',
        child: const Icon(Icons.edit_note),
      ),
    );
  }
}
