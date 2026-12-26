import 'package:flutter/material.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/screens/devotion/devotional_section.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

/// One day's devotional, rendered.
///
/// Purely presentational: it receives a [Devotional] and callbacks, and holds no
/// providers. The previous version took `ThemeProvider`, `TtsProvider`,
/// `FontSizeProvider`, an `isCollapsed` flag and a shared `ScrollController` as
/// constructor arguments, which is what made it impossible to style from the
/// theme or to test in isolation.
class DevotionalContent extends StatelessWidget {
  const DevotionalContent({
    super.key,
    required this.devotional,
    required this.isSpeaking,
    required this.onToggleSpeech,
    required this.onShare,
    required this.onOpenJournal,
    required this.onOpenScripture,
    required this.onOpenMemoryVerse,
    this.dayPosition,
    this.dayTotal,
  });

  final Devotional devotional;
  final bool isSpeaking;
  final VoidCallback onToggleSpeech;
  final VoidCallback onShare;
  final VoidCallback onOpenJournal;
  final VoidCallback onOpenScripture;
  final VoidCallback onOpenMemoryVerse;

  /// Position within the year, for the "Day 12 of 365" line. Optional.
  final int? dayPosition;
  final int? dayTotal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return CustomScrollView(
      // Each page scrolls independently. Left to default, every page in the
      // PageView would attach to the same PrimaryScrollController, and two
      // pages are alive at once during a swipe. The old reader instead shared
      // one explicit ScrollController across all pages, which has the same
      // defect.
      primary: false,
      slivers: [
        SliverAppBar(
          expandedHeight: 192,
          pinned: true,
          // No manual scroll-offset tracking. The old screen listened to a
          // ScrollController to decide whether the title was "collapsed", then
          // picked icon colours from a four-branch ternary on that flag and the
          // theme brightness. With the header and the bar sharing one colour
          // role, the icons are simply onPrimaryContainer at every scroll
          // position.
          backgroundColor: cs.primaryContainer,
          foregroundColor: cs.onPrimaryContainer,
          surfaceTintColor: Colors.transparent,
          iconTheme: IconThemeData(color: cs.onPrimaryContainer),
          actionsIconTheme: IconThemeData(color: cs.onPrimaryContainer),
          flexibleSpace: FlexibleSpaceBar(
            titlePadding: const EdgeInsetsDirectional.only(
              start: 56,
              end: Spacing.md,
              bottom: Spacing.md,
            ),
            expandedTitleScale: 1.25,
            title: Text(
              devotional.mediumFormattedDate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: cs.onPrimaryContainer),
            ),
            background: Container(
              color: cs.primaryContainer,
              padding: EdgeInsets.fromLTRB(
                Spacing.md,
                MediaQuery.paddingOf(context).top + kToolbarHeight + Spacing.xxs,
                Spacing.md,
                Spacing.xxl,
              ),
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${devotional.date.year}',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                  if (dayPosition != null && dayTotal != null) ...[
                    const SizedBox(height: Spacing.xxs),
                    Text(
                      'Day $dayPosition of $dayTotal',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onPrimaryContainer.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: isSpeaking ? 'Pause reading aloud' : 'Read aloud',
              icon: Icon(
                isSpeaking
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_fill_outlined,
              ),
              onPressed: onToggleSpeech,
            ),
            IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.share_outlined),
              onPressed: onShare,
            ),
            IconButton(
              tooltip: 'My reflections',
              icon: const Icon(Icons.auto_stories_outlined),
              onPressed: onOpenJournal,
            ),
          ],
        ),

        SliverToBoxAdapter(
          child: Center(
            // Caps the line length on tablets and foldables. Prose set across a
            // full 1000px width is materially harder to read.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Layout.readingMeasure),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.md,
                  Spacing.lg,
                  Spacing.md,
                  Spacing.xxl + Spacing.xl, // clears the FAB
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DevotionalSection(
                      part: DevotionalPart.topic,
                      content: devotional.topic,
                    ),
                    DevotionalSection(
                      part: DevotionalPart.scripture,
                      content: devotional.scriptureRef,
                      onTap: onOpenScripture,
                    ),
                    DevotionalSection(
                      part: DevotionalPart.memoryVerse,
                      content: devotional.memoryVerse ?? '',
                      reference: devotional.memoryVerseRef,
                      onTap: onOpenMemoryVerse,
                    ),
                    DevotionalSection(
                      part: DevotionalPart.message,
                      content: devotional.message,
                    ),
                    DevotionalSection(
                      part: DevotionalPart.wisdomShot,
                      content: devotional.wisdomShot ?? '',
                    ),
                    DevotionalSection(
                      part: DevotionalPart.prayer,
                      content: devotional.prayer ?? '',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
