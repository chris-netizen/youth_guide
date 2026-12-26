import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:youth_guide/screens/app_skeleton.dart';
import 'package:youth_guide/service/providers/devotional_provider.dart';
import 'package:youth_guide/utils.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _splashDuration = Duration(milliseconds: 2800);

  Timer? _navigationTimer;
  late final AnimationController _entrance;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fade = CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic));

    _entrance.forward();
    _navigationTimer = Timer(_splashDuration, _goToApp);
  }

  @override
  void dispose() {
    // Cancel pending navigation before teardown so disposed state is never hit.
    _navigationTimer?.cancel();
    _navigationTimer = null;
    _entrance.dispose();
    super.dispose();
  }

  void _goToApp() {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const AppSkeleton(),
        transitionDuration: Motion.slow,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Works both inside MyApp (reading the active edition if cached) and
    // standalone in widget tests where DevotionalProvider is not mounted.
    DevotionalProvider? provider;
    try {
      provider = Provider.of<DevotionalProvider>(context, listen: false);
    } catch (_) {
      provider = null;
    }

    final info = provider?.selectedYearInfo;
    final year = info?.year ?? EditionDefaults.year;
    final hasCustomTheme = info?.annualTheme?.trim().isNotEmpty ?? false;
    final themeHeadline = hasCustomTheme
        ? info!.annualTheme!.trim()
        : EditionDefaults.conferenceTheme;
    final themeRef = hasCustomTheme ? null : EditionDefaults.themeReference;

    const bgTop = Color(0xFF141838);
    const bgMid = Color(0xFF232A5C);
    const bgBottom = Color(0xFF10132C);
    const goldBright = BrandColors.goldLight;
    const ivory = Color(0xFFFDFBF7);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: bgTop,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Deep Methodist blue vertical gradient
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [bgTop, bgMid, bgBottom],
                  stops: [0.0, 0.48, 1.0],
                ),
              ),
            ),

            // Subtle radiant light halo & sacred geometry backdrop
            const CustomPaint(painter: _SplashBackdropPainter()),

            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.lg,
                  vertical: Spacing.lg,
                ),
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: Column(
                      children: [
                        const Spacer(flex: 2),

                        // Official Methodist Church Nigeria crest in a gold-trimmed medallion
                        Container(
                          width: 118,
                          height: 118,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: goldBright.withValues(alpha: 0.65),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: goldBright.withValues(alpha: 0.22),
                                blurRadius: 34,
                                spreadRadius: 4,
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(8),
                            child: ClipOval(
                              child: Image.asset(
                                'assets/app_logo.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: Spacing.lg),

                        Text(
                          'METHODIST CHURCH NIGERIA',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: goldBright,
                            letterSpacing: 2.4,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: Spacing.sm),

                        Text(
                          'Young Mind Reflection',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: ivory,
                            fontSize: 30,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                          ),
                        ),

                        const SizedBox(height: Spacing.md),

                        // Gold-trimmed year pill with flanking rules
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 36,
                              height: 1,
                              color: goldBright.withValues(alpha: 0.45),
                            ),
                            const SizedBox(width: Spacing.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Spacing.md,
                                vertical: Spacing.xxs + 2,
                              ),
                              decoration: BoxDecoration(
                                color: goldBright.withValues(alpha: 0.14),
                                borderRadius: const BorderRadius.all(Radii.pill),
                                border: Border.all(
                                  color: goldBright.withValues(alpha: 0.55),
                                ),
                              ),
                              child: Text(
                                '$year EDITION',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: goldBright,
                                  letterSpacing: 1.6,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: Spacing.sm),
                            Container(
                              width: 36,
                              height: 1,
                              color: goldBright.withValues(alpha: 0.45),
                            ),
                          ],
                        ),

                        const SizedBox(height: Spacing.xl),

                        // Conference Theme Panel
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.lg,
                              vertical: Spacing.md + 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: Radii.cardShape,
                              border: Border.all(
                                color: goldBright.withValues(alpha: 0.28),
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'CONFERENCE THEME',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: goldBright.withValues(alpha: 0.9),
                                    letterSpacing: 1.8,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: Spacing.xs + 2),
                                Text(
                                  '“$themeHeadline”',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: ivory,
                                    height: 1.4,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (themeRef != null) ...[
                                  const SizedBox(height: Spacing.xs),
                                  Text(
                                    '— $themeRef',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: goldBright,
                                      fontStyle: FontStyle.italic,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),

                        const Spacer(flex: 3),

                        Text(
                          'Directorate of Evangelism & Discipleship',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: ivory.withValues(alpha: 0.65),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplashBackdropPainter extends CustomPainter {
  const _SplashBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.30);

    // Warm golden radiance behind the crest
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          BrandColors.goldLight.withValues(alpha: 0.16),
          BrandColors.goldLight.withValues(alpha: 0.04),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.65));

    canvas.drawCircle(center, size.width * 0.65, glowPaint);

    // Subtle concentric rings framing the crest area
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = BrandColors.goldLight.withValues(alpha: 0.07);

    canvas.drawCircle(center, size.width * 0.34, ringPaint);
    canvas.drawCircle(center, size.width * 0.52, ringPaint);
    canvas.drawCircle(center, size.width * 0.72, ringPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
