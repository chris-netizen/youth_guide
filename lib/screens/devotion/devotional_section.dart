import 'package:flutter/material.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

/// Which part of a devotional a section holds.
///
/// This replaces the `isQuote` / `isPrayer` boolean pair. Booleans described
/// *appearance*, so adding a seventh part of a devotional meant adding another
/// flag and another branch in the styling logic — and two flags could be set at
/// once, which had no defined meaning. A section now says what it *is*, and the
/// widget decides how that should look.
enum DevotionalPart {
  topic,
  scripture,
  memoryVerse,
  message,
  wisdomShot,
  prayer;

  String get label => switch (this) {
        DevotionalPart.topic => 'TOPIC',
        DevotionalPart.scripture => 'TODAY’S READING',
        DevotionalPart.memoryVerse => 'MEMORY VERSE',
        DevotionalPart.message => 'MESSAGE',
        DevotionalPart.wisdomShot => 'WISDOM SHOT',
        DevotionalPart.prayer => 'PRAYER',
      };

  IconData? get icon => switch (this) {
        DevotionalPart.scripture => Icons.menu_book_outlined,
        DevotionalPart.wisdomShot => Icons.auto_awesome_outlined,
        DevotionalPart.prayer => Icons.volunteer_activism_outlined,
        _ => null,
      };
}

/// One labelled part of a devotional.
///
/// Takes no `isDarkMode` flag. A widget should never need to be told the
/// brightness — `Theme.of(context)` already knows, and passing it down meant
/// every caller had to remember to, which is why some parts of the old reader
/// stayed the wrong colour after a theme change.
class DevotionalSection extends StatelessWidget {
  const DevotionalSection({
    super.key,
    required this.part,
    required this.content,
    this.reference,
    this.onTap,
  });

  final DevotionalPart part;
  final String content;

  /// For [DevotionalPart.memoryVerse]: the reference the words came from.
  final String? reference;

  /// Opens the passage in the Bible reader.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (content.trim().isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel(part: part),
          const SizedBox(height: Spacing.xs),
          _body(context),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);

    return switch (part) {
      // The topic is the day's headline — set in the display serif rather than
      // as body text with a bold run.
      DevotionalPart.topic => Text(
          content,
          style: theme.textTheme.headlineSmall,
        ),

      // The reading is an action, not prose: it opens the Bible.
      DevotionalPart.scripture => _ScriptureChip(
          reference: content,
          onTap: onTap,
        ),

      // Scripture gets a left rule. It is the oldest and clearest convention
      // for a block quotation and needs no colour to work.
      DevotionalPart.memoryVerse => _RuledQuote(
          content: content,
          reference: reference,
          onTap: onTap,
        ),

      DevotionalPart.message => Text(
          content,
          style: theme.textTheme.bodyLarge,
        ),

      DevotionalPart.wisdomShot => _TintedCard(
          content: content,
          italic: true,
          tint: theme.colorScheme.tertiaryContainer,
          onTint: theme.colorScheme.onTertiaryContainer,
        ),

      DevotionalPart.prayer => _TintedCard(
          content: content,
          italic: false,
          tint: theme.colorScheme.secondaryContainer,
          onTint: theme.colorScheme.onSecondaryContainer,
        ),
    };
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.part});

  final DevotionalPart part;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = part.icon;

    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: theme.colorScheme.secondary),
          const SizedBox(width: Spacing.xxs + 2),
        ],
        // Excluded from the accessibility tree: a screen reader announcing
        // "T O P I C" in caps adds nothing over the content that follows, and
        // the visual label is decoration for sighted scanning.
        ExcludeSemantics(
          child: Text(part.label, style: theme.textTheme.titleSmall),
        ),
      ],
    );
  }
}

/// The day's passage, presented as something you can open.
class _ScriptureChip extends StatelessWidget {
  const _ScriptureChip({required this.reference, this.onTap});

  final String reference;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Semantics(
      button: onTap != null,
      label: onTap != null ? 'Open $reference in the Bible' : reference,
      child: Material(
        color: cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radii.small),
          side: BorderSide(color: cs.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: Spacing.xs + 2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Text(
                    reference,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: cs.onSurface,
                    ),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: Spacing.xs),
                  Icon(Icons.arrow_outward, size: 15, color: cs.primary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A block quotation with an accent rule down its left edge.
class _RuledQuote extends StatelessWidget {
  const _RuledQuote({required this.content, this.reference, this.onTap});

  final String content;
  final String? reference;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasRef = reference != null && reference!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.only(left: Spacing.sm),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: cs.secondary, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            content,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
          if (hasRef) ...[
            const SizedBox(height: Spacing.xs),
            Semantics(
              button: onTap != null,
              label: onTap != null
                  ? 'Open ${reference!} in the Bible'
                  : reference,
              child: InkWell(
                onTap: onTap,
                borderRadius: const BorderRadius.all(Radii.small),
                child: Padding(
                  // Padding rather than a bare tap on the text, so the target
                  // clears the 48px minimum.
                  padding: const EdgeInsets.symmetric(
                    vertical: Spacing.xs,
                    horizontal: Spacing.xxs,
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      reference!,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A softly tinted panel, for the parts of a devotional that are set apart from
/// the running text.
class _TintedCard extends StatelessWidget {
  const _TintedCard({
    required this.content,
    required this.italic,
    required this.tint,
    required this.onTint,
  });

  final String content;
  final bool italic;
  final Color tint;
  final Color onTint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: Radii.cardShape,
      ),
      child: Text(
        content,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: onTint,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        ),
      ),
    );
  }
}
