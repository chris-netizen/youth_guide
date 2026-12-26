import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:youth_guide/service/providers/devotional_provider.dart';
import 'package:youth_guide/utils.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

/// Displays the annual edition's Foreword, Conference Theme, Watchword, and
/// Directorate sign-off — loaded from Supabase (`devotional_year`) with the
/// bundled 2027 edition front-matter as an immediate offline default.
class AppForeward extends StatefulWidget {
  const AppForeward({super.key});

  @override
  State<AppForeward> createState() => _AppForewardState();
}

class _AppForewardState extends State<AppForeward> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await context.read<DevotionalProvider>().loadYearInfo();
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final provider = context.watch<DevotionalProvider>();
    final info = provider.selectedYearInfo;

    final editionYear = info?.year ?? EditionDefaults.year;
    final editionTitle = (info?.title.trim().isNotEmpty ?? false)
        ? info!.title.trim()
        : EditionDefaults.title;
    final conferenceTheme = (info?.annualTheme?.trim().isNotEmpty ?? false)
        ? info!.annualTheme!.trim()
        : '${EditionDefaults.conferenceTheme} ${EditionDefaults.themeReference}';
    final watchword = (info?.watchword?.trim().isNotEmpty ?? false)
        ? info!.watchword!.trim()
        : EditionDefaults.watchword;
    final forewordText = (info?.foreword?.trim().isNotEmpty ?? false)
        ? info!.foreword!.trim()
        : EditionDefaults.foreword;
    final authorBlock = (info?.forewordAuthor?.trim().isNotEmpty ?? false)
        ? info!.forewordAuthor!.trim()
        : EditionDefaults.forewordAuthor;

    final authorLines = authorBlock
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Foreword')),
      body: _loading && info == null && provider.entries.isNotEmpty
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(Spacing.md),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: Layout.readingMeasure),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Edition Hero Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(Spacing.lg),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: Radii.cardShape,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ClipOval(
                                  child: Container(
                                    color: Colors.white,
                                    padding: const EdgeInsets.all(3),
                                    child: Image.asset(
                                      'assets/app_logo.png',
                                      width: 36,
                                      height: 36,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: Spacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'METHODIST CHURCH NIGERIA',
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          color: cs.onPrimaryContainer,
                                        ),
                                      ),
                                      Text(
                                        'Directorate of Evangelism & Discipleship',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onPrimaryContainer.withValues(alpha: 0.8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Spacing.md),
                            Text(
                              editionTitle,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: Spacing.lg),

                      // Conference Theme Callout
                      Text(
                        '$editionYear CONFERENCE THEME',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: Spacing.xs),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(Spacing.md),
                        decoration: BoxDecoration(
                          color: cs.tertiaryContainer,
                          borderRadius: Radii.cardShape,
                        ),
                        child: Text(
                          conferenceTheme,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: cs.onTertiaryContainer,
                          ),
                        ),
                      ),

                      const SizedBox(height: Spacing.md),

                      // Watchword Callout
                      Text('WATCHWORD', style: theme.textTheme.titleSmall),
                      const SizedBox(height: Spacing.xs),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(Spacing.md),
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          borderRadius: Radii.cardShape,
                        ),
                        child: Text(
                          '“$watchword”',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: cs.onSecondaryContainer,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),

                      const SizedBox(height: Spacing.lg),

                      // Foreword Body
                      Text('FOREWORD', style: theme.textTheme.titleSmall),
                      const SizedBox(height: Spacing.sm),
                      Text(
                        forewordText,
                        style: theme.textTheme.bodyLarge,
                      ),

                      // Author Sign-off
                      if (authorLines.isNotEmpty) ...[
                        const SizedBox(height: Spacing.lg),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.only(left: Spacing.md),
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(color: cs.secondary, width: 3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                authorLines.first,
                                style: theme.textTheme.titleMedium,
                              ),
                              for (final line in authorLines.skip(1)) ...[
                                const SizedBox(height: 2),
                                Text(
                                  line,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: Spacing.xxl),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
