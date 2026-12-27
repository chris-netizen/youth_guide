import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youth_guide/screens/speech/speech.dart';
import 'package:youth_guide/service/database/versions.dart';
import 'package:youth_guide/service/notifications/reminder_service.dart';
import 'package:youth_guide/service/providers/bible_provider.dart';
import 'package:youth_guide/service/providers/devotional_provider.dart';
import 'package:youth_guide/service/providers/font_provider.dart';
import 'package:youth_guide/service/providers/reminder_provider.dart';
import 'package:youth_guide/service/providers/theme_provider.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _devName = 'Deji Somoye';
  static const _devWebsiteLabel = 'www.dejisomoye.me';
  static const _devWebsiteUrl = 'https://www.dejisomoye.me';
  static const _devEmail = 'adedejisomoye1@gmail.com';

  String? _version;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = packageInfo.version);
  }

  Future<void> _copyToClipboard(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard.')),
    );
  }

  Future<void> _launchExternal(Uri uri, {required String fallbackCopy, required String label}) async {
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await _copyToClipboard(fallbackCopy, label);
      }
    } catch (_) {
      await _copyToClipboard(fallbackCopy, label);
    }
  }

  void _openDeveloperSheet() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            0,
            Spacing.lg,
            Spacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('BUILT BY', style: theme.textTheme.titleSmall),
              const SizedBox(height: Spacing.xxs),
              Text(_devName, style: theme.textTheme.headlineSmall),
              const SizedBox(height: Spacing.xxs),
              Text(
                'Need a mobile app or website? Get in touch.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: Spacing.md),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.language_outlined, color: cs.primary),
                      title: const Text('Website'),
                      subtitle: const Text(_devWebsiteLabel),
                      trailing: IconButton(
                        tooltip: 'Copy website',
                        icon: const Icon(Icons.copy_outlined, size: 18),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _copyToClipboard(_devWebsiteLabel, 'Website');
                        },
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _launchExternal(
                          Uri.parse(_devWebsiteUrl),
                          fallbackCopy: _devWebsiteLabel,
                          label: 'Website',
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.mail_outline, color: cs.primary),
                      title: const Text('Email'),
                      subtitle: const Text(_devEmail),
                      trailing: IconButton(
                        tooltip: 'Copy email',
                        icon: const Icon(Icons.copy_outlined, size: 18),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _copyToClipboard(_devEmail, 'Email');
                        },
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _launchExternal(
                          Uri(
                            scheme: 'mailto',
                            path: _devEmail,
                            queryParameters: const {
                              'subject': 'Hello from Young Mind Reflection App',
                            },
                          ),
                          fallbackCopy: _devEmail,
                          label: 'Email',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final themeProvider = context.watch<ThemeProvider>();
    final fontProvider = context.watch<FontSizeProvider>();
    final bibleProvider = context.watch<LocalBibleProvider>();
    final reminderProvider = context.watch<ReminderProvider>();
    final devotionalProvider = context.read<DevotionalProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.sm,
              Spacing.md,
              Spacing.xs,
            ),
            child: Text('APPEARANCE', style: theme.textTheme.titleSmall),
          ),

          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('Theme'),
            trailing: DropdownButton<ThemeMode>(
              value: themeProvider.themeMode,
              underline: const SizedBox.shrink(),
              onChanged: (mode) {
                if (mode != null) themeProvider.setTheme(mode);
              },
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
              ],
            ),
          ),

          ListTile(
            leading: const Icon(Icons.text_fields),
            title: const Text('Reading text size'),
            subtitle: Slider(
              value: fontProvider.fontSize,
              min: 12.0,
              max: 20.0,
              divisions: 4,
              label: '${fontProvider.fontSize.toStringAsFixed(0)} pt',
              onChanged: fontProvider.setFontSize,
            ),
            trailing: IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Reset text size',
              onPressed: fontProvider.resetFontSize,
            ),
          ),

          const Divider(),

          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.xs,
              Spacing.md,
              Spacing.xs,
            ),
            child: Text('READING', style: theme.textTheme.titleSmall),
          ),

          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Bible version'),
            trailing: DropdownButton<String>(
              value: bibleProvider.selectedVersion,
              underline: const SizedBox.shrink(),
              onChanged: (newVersion) {
                if (newVersion != null) bibleProvider.setVersion(newVersion);
              },
              items: [
                AppVersions.kjv.name,
                AppVersions.niv.name,
                AppVersions.nkjv.name,
                AppVersions.nlt.name,
              ]
                  .map(
                    (version) => DropdownMenuItem(
                      value: version,
                      child: Text(version),
                    ),
                  )
                  .toList(),
            ),
          ),

          const Divider(),

          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.xs,
              Spacing.md,
              Spacing.xs,
            ),
            child: Text('REMINDERS', style: theme.textTheme.titleSmall),
          ),

          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Daily devotional reminders'),
            subtitle: const Text(
              'Morning study reminder, plus one night follow-up only if unread.',
            ),
            value: reminderProvider.enabled,
            onChanged: (value) async {
              await reminderProvider.setEnabled(
                value,
                devotionalForDate: devotionalProvider.forDate,
              );
              if (!context.mounted) return;
              if (value && !reminderProvider.enabled) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Please allow notifications in system settings to enable reminders.',
                    ),
                  ),
                );
              }
            },
          ),

          if (reminderProvider.enabled) ...[
            ListTile(
              leading: const Icon(Icons.wb_sunny_outlined),
              title: const Text('Morning reminder'),
              subtitle: const Text('Daily scripture notification'),
              trailing: Text(
                reminderProvider.morningTime.format(context),
                style: theme.textTheme.labelLarge?.copyWith(color: cs.primary),
              ),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: reminderProvider.morningTime,
                );
                if (picked == null || !context.mounted) return;
                await reminderProvider.setMorningTime(
                  picked,
                  devotionalForDate: devotionalProvider.forDate,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.nightlight_outlined),
              title: const Text('Night follow-up'),
              subtitle: const Text('Sent only if you haven’t read yet'),
              trailing: Text(
                reminderProvider.eveningTime.format(context),
                style: theme.textTheme.labelLarge?.copyWith(color: cs.primary),
              ),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: reminderProvider.eveningTime,
                );
                if (picked == null || !context.mounted) return;
                final morningMins = reminderProvider.morningTime.hour * 60 +
                    reminderProvider.morningTime.minute;
                final pickedMins = picked.hour * 60 + picked.minute;
                if (pickedMins <= morningMins) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Night follow-up time should be later than the morning reminder.',
                      ),
                    ),
                  );
                  return;
                }
                await reminderProvider.setEveningTime(
                  picked,
                  devotionalForDate: devotionalProvider.forDate,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.mark_chat_unread_outlined),
              title: const Text('Preview reminder notification'),
              subtitle: const Text('Send a sample reminder right now'),
              trailing: const Icon(Icons.send_outlined, size: 18),
              onTap: () async {
                await DevotionalReminderService.instance.showTestNotification(
                  devotionalProvider.today ??
                      (devotionalProvider.entries.isNotEmpty
                          ? devotionalProvider.entries.first
                          : null),
                );
              },
            ),
          ],

          const Divider(),

          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.xs,
              Spacing.md,
              Spacing.xs,
            ),
            child: Text('ABOUT', style: theme.textTheme.titleSmall),
          ),

          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Directorate of Evangelism'),
            subtitle: const Text('Edition foreword'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppForeward()),
              );
            },
          ),

          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About Young Mind Reflection'),
            subtitle: _version != null ? Text('Version $_version') : null,
            onTap: () {
              showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: Row(
                    children: [
                      ClipOval(
                        child: Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(3),
                          child: Image.asset(
                            'assets/app_logo.png',
                            width: 34,
                            height: 34,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Young Mind Reflection',
                              style: theme.textTheme.titleMedium,
                            ),
                            if (_version != null)
                              Text(
                                'Version $_version',
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily devotional guide by the Methodist Church Nigeria, '
                        'Directorate of Evangelism and Discipleship.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: Spacing.md),
                      Text(
                        'Built by $_devName · $_devWebsiteLabel',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: Spacing.xl),

          // Quiet, understated developer colophon at the foot of Settings.
          Center(
            child: InkWell(
              onTap: _openDeveloperSheet,
              borderRadius: const BorderRadius.all(Radii.pill),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.sm,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Crafted by ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                      ),
                    ),
                    Text(
                      _devName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: Spacing.xxs),
                    Icon(
                      Icons.arrow_outward,
                      size: 13,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: Spacing.md),
        ],
      ),
    );
  }
}
