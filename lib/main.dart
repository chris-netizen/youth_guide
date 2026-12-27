import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:youth_guide/config/supabase_config.dart';
import 'package:youth_guide/screens/splash_screen/splash.dart';
import 'package:youth_guide/service/database/versions.dart';
import 'package:youth_guide/service/notifications/reminder_service.dart';
import 'package:youth_guide/service/providers/bible_provider.dart';
import 'package:youth_guide/service/providers/devotional_provider.dart';
import 'package:youth_guide/service/providers/font_provider.dart';
import 'package:youth_guide/service/providers/reminder_provider.dart';
import 'package:youth_guide/service/providers/theme_provider.dart';
import 'package:youth_guide/service/providers/tts_provider.dart';
import 'package:youth_guide/service/repository/devotional_cache.dart';
import 'package:youth_guide/service/repository/devotional_repository.dart';
import 'package:youth_guide/utils/app_theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MobileAds.instance.initialize();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );

  // Firebase remains initialised for Analytics / Messaging configured in Android.
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase initialisation skipped: $e');
  }

  try {
    await DevotionalReminderService.instance.initialize();
  } catch (e) {
    debugPrint('Notification initialisation skipped: $e');
  }

  await Versions.instance.loadBibleVersions();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => TtsProvider()),
        ChangeNotifierProvider(create: (_) => FontSizeProvider()),
        ChangeNotifierProvider(create: (_) => LocalBibleProvider()),
        ChangeNotifierProvider(create: (_) => ReminderProvider()),

        // Content is fetched from Supabase once per year, persisted locally for
        // offline reading, and served from memory thereafter.
        ChangeNotifierProvider(
          create: (_) => DevotionalProvider(
            repository: SupabaseDevotionalRepository(),
            cache: SharedPrefsDevotionalCache(),
          ),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // The font-size preference feeds the theme's type ramp, so one setting
    // scales every piece of text in the app.
    return Consumer2<ThemeProvider, FontSizeProvider>(
      builder: (context, themeProvider, fontProvider, _) {
        final scale = AppTheme.scaleForFontSize(fontProvider.fontSize);

        return MaterialApp(
          title: 'Young Mind Reflection',
          debugShowCheckedModeBanner: false,
          themeMode: themeProvider.themeMode,
          theme: AppTheme.light(textScale: scale),
          darkTheme: AppTheme.dark(textScale: scale),
          home: const SplashScreen(),
        );
      },
    );
  }
}
