import 'package:flutter/material.dart';
import 'package:youth_guide/model/journal.dart';
import 'package:youth_guide/service/database/sqldb.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

class JournalListScreen extends StatefulWidget {
  const JournalListScreen({super.key});

  @override
  State<JournalListScreen> createState() => _JournalListScreenState();
}

class _JournalListScreenState extends State<JournalListScreen> {
  final DatabaseHelper _db = DatabaseHelper();
  late Future<List<JournalEntry>> _entriesFuture;

  @override
  void initState() {
    super.initState();
    _entriesFuture = _loadEntries();
  }

  Future<List<JournalEntry>> _loadEntries() async {
    final entries = await _db.getEntries();
    return entries.reversed.toList();
  }

  Future<void> _reload() async {
    setState(() {
      _entriesFuture = _loadEntries();
    });
    await _entriesFuture;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('My Reflections')),
      body: FutureBuilder<List<JournalEntry>>(
        future: _entriesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 44, color: cs.error),
                    const SizedBox(height: Spacing.md),
                    Text('Could not load reflections', style: theme.textTheme.titleMedium),
                    const SizedBox(height: Spacing.md),
                    OutlinedButton.icon(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final entries = snapshot.data ?? const [];
          if (entries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.edit_note_outlined,
                      size: 48,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(height: Spacing.md),
                    Text('No reflections yet', style: theme.textTheme.titleMedium),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      'Tap the pencil button while reading a devotional to save your personal thoughts here.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(Spacing.md),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: Spacing.sm),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(
                      Spacing.md,
                      Spacing.xs,
                      Spacing.xs,
                      Spacing.xs,
                    ),
                    title: Text(
                      entry.devotionalTopic,
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: Spacing.xxs),
                        Text(entry.date, style: theme.textTheme.bodySmall),
                        const SizedBox(height: Spacing.xs),
                        Text(
                          entry.reflection,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => _showEntryDetails(entry),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') {
                          _editEntry(entry);
                        } else if (action == 'delete' && entry.id != null) {
                          _deleteEntry(entry.id!);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 20),
                              SizedBox(width: Spacing.sm),
                              Text('Edit'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, size: 20, color: cs.error),
                              const SizedBox(width: Spacing.sm),
                              Text('Delete', style: TextStyle(color: cs.error)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  void _showEntryDetails(JournalEntry entry) {
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(entry.devotionalTopic),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(entry.date, style: theme.textTheme.titleSmall),
              const SizedBox(height: Spacing.md),
              Text(entry.reflection, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _editEntry(JournalEntry entry) async {
    final controller = TextEditingController(text: entry.reflection);

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit reflection'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Update your reflection…',
          ),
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
      ),
    );

    if (saved != true || controller.text.trim().isEmpty) return;

    await _db.updateEntry(
      JournalEntry(
        id: entry.id,
        date: entry.date,
        devotionalTopic: entry.devotionalTopic,
        reflection: controller.text.trim(),
        devotionalContent: entry.devotionalContent,
      ),
    );
    if (!mounted) return;
    await _reload();
  }

  Future<void> _deleteEntry(int id) async {
    final cs = Theme.of(context).colorScheme;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete reflection'),
        content: const Text('Are you sure you want to delete this entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _db.deleteEntry(id);
    if (!mounted) return;
    await _reload();
  }
}
