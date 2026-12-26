import 'package:flutter/material.dart';
import 'package:youth_guide/screens/bible/bible_screen.dart';
import 'package:youth_guide/screens/devotion/devotional_days.dart';
import 'package:youth_guide/screens/journal/journal_screen.dart';
import 'package:youth_guide/screens/settings/settings.dart';

/// The app shell: four tabs.
class AppSkeleton extends StatefulWidget {
  const AppSkeleton({super.key});

  @override
  State<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends State<AppSkeleton> {
  int _currentIndex = 0;

  static const _destinations = <NavigationDestination>[
    NavigationDestination(
      icon: Icon(Icons.auto_stories_outlined),
      selectedIcon: Icon(Icons.auto_stories),
      label: 'Today',
    ),
    NavigationDestination(
      icon: Icon(Icons.menu_book_outlined),
      selectedIcon: Icon(Icons.menu_book),
      label: 'Bible',
    ),
    NavigationDestination(
      icon: Icon(Icons.edit_note_outlined),
      selectedIcon: Icon(Icons.edit_note),
      label: 'Journal',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: 'Settings',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps each tab alive, so scroll position, the chapter you
      // were reading and any part-written journal entry survive a tab switch.
      // The previous shell rebuilt the selected page from scratch each time.
      body: IndexedStack(
        index: _currentIndex,
        children: const [
          DevotionalCalendarPage(),
          BibleScreen(),
          JournalListScreen(),
          SettingsPage(),
        ],
      ),
      // Material 3's NavigationBar, replacing BottomNavigationBar: taller rows,
      // a selection pill, and distinct filled icons for the active tab. The
      // old bar relied on colour alone to show which tab was selected, which
      // is the one cue a colour-blind user may not get.
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        destinations: _destinations,
        onDestinationSelected: (index) =>
            setState(() => _currentIndex = index),
      ),
    );
  }
}
