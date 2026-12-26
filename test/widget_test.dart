// Tests for the parts of the app that do not need platform plugins.
//
// Pumping `MyApp` wholesale is not useful here: its tree reaches Firebase,
// Google Mobile Ads, sqflite and Supabase, none of which exist in a plain
// `flutter test` VM. These tests cover the state and widgets we own instead.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youth_guide/screens/splash_screen/splash.dart';
import 'package:youth_guide/service/providers/font_provider.dart';
import 'package:youth_guide/service/providers/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ThemeProvider', () {
    test('follows the system theme by default', () async {
      final provider = ThemeProvider();
      await provider.loaded;

      expect(provider.themeMode, ThemeMode.system);
    });

    test('toggleTheme switches between dark and light', () async {
      final provider = ThemeProvider();
      await provider.loaded;

      provider.toggleTheme(true);
      expect(provider.themeMode, ThemeMode.dark);
      expect(provider.isDarkMode, isTrue);

      provider.toggleTheme(false);
      expect(provider.themeMode, ThemeMode.light);
      expect(provider.isDarkMode, isFalse);
    });

    test('setTheme stores the requested mode', () async {
      final provider = ThemeProvider();
      await provider.loaded;

      provider.setTheme(ThemeMode.dark);
      expect(provider.themeMode, ThemeMode.dark);

      provider.setTheme(ThemeMode.system);
      expect(provider.themeMode, ThemeMode.system);
    });

    test('notifies listeners once per actual change', () async {
      final provider = ThemeProvider();
      await provider.loaded;

      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.setTheme(ThemeMode.dark);
      provider.setTheme(ThemeMode.dark); // no-op, already dark
      provider.setTheme(ThemeMode.light);

      expect(notifications, 2);
    });
  });

  group('ThemeProvider persistence', () {
    test('restores the stored mode on startup', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'dark'});

      final provider = ThemeProvider();
      await provider.loaded;

      expect(provider.themeMode, ThemeMode.dark);
    });

    test('a chosen mode survives a restart', () async {
      final first = ThemeProvider();
      await first.loaded;
      first.setTheme(ThemeMode.dark);
      await pumpEventQueue();

      final second = ThemeProvider();
      await second.loaded;

      expect(second.themeMode, ThemeMode.dark);
    });

    test('ignores an unrecognised stored value', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'sepia'});

      final provider = ThemeProvider();
      await provider.loaded;

      expect(provider.themeMode, ThemeMode.system);
    });

    test('a choice made during the initial load is not overwritten', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'dark'});

      final provider = ThemeProvider();
      provider.setTheme(ThemeMode.light); // beats the disk read
      await provider.loaded;

      expect(provider.themeMode, ThemeMode.light);
    });
  });

  group('FontSizeProvider', () {
    test('starts at the 16pt default', () async {
      final provider = FontSizeProvider();
      await provider.loaded;

      expect(provider.fontSize, FontSizeProvider.defaultFontSize);
    });

    test('setFontSize then resetFontSize round-trips to the default', () async {
      final provider = FontSizeProvider();
      await provider.loaded;

      provider.setFontSize(20.0);
      expect(provider.fontSize, 20.0);

      provider.resetFontSize();
      expect(provider.fontSize, FontSizeProvider.defaultFontSize);
    });

    test('clamps sizes to the settings slider bounds', () async {
      final provider = FontSizeProvider();
      await provider.loaded;

      provider.setFontSize(99.0);
      expect(provider.fontSize, FontSizeProvider.maxFontSize);

      provider.setFontSize(1.0);
      expect(provider.fontSize, FontSizeProvider.minFontSize);
    });

    test('notifies listeners once per actual change', () async {
      final provider = FontSizeProvider();
      await provider.loaded;

      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.setFontSize(20.0);
      provider.setFontSize(20.0); // no-op, already 20
      provider.resetFontSize();

      expect(notifications, 2);
    });
  });

  group('FontSizeProvider persistence', () {
    test('restores the stored size on startup', () async {
      SharedPreferences.setMockInitialValues({'fontSize': 18.0});

      final provider = FontSizeProvider();
      await provider.loaded;

      expect(provider.fontSize, 18.0);
    });

    test('a chosen size survives a restart', () async {
      final first = FontSizeProvider();
      await first.loaded;
      first.setFontSize(12.0);
      await pumpEventQueue();

      final second = FontSizeProvider();
      await second.loaded;

      expect(second.fontSize, 12.0);
    });

    test('clamps an out-of-range stored size', () async {
      SharedPreferences.setMockInitialValues({'fontSize': 99.0});

      final provider = FontSizeProvider();
      await provider.loaded;

      expect(provider.fontSize, FontSizeProvider.maxFontSize);
    });

    test('a choice made during the initial load is not overwritten', () async {
      SharedPreferences.setMockInitialValues({'fontSize': 12.0});

      final provider = FontSizeProvider();
      provider.setFontSize(20.0); // beats the disk read
      await provider.loaded;

      expect(provider.fontSize, 20.0);
    });
  });

  group('SplashScreen', () {
    testWidgets('renders the splash artwork', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SplashScreen()));

      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('cancels its navigation timer when disposed', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SplashScreen()));

      // Tear the splash screen down before its 3s timer fires.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

      // A still-live timer makes the test binding fail with "pending timers",
      // so arriving at the end of this test is the assertion.
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(SplashScreen), findsNothing);
    });
  });
}
