import 'package:flutter/material.dart';

/// The design system's raw values.
///
/// Everything visual in the app should resolve to something in this file or to
/// `Theme.of(context)`. A literal `16` for padding or a hex colour inside a
/// widget is the thing this file exists to prevent — once sizes and colours are
/// scattered across screens, "make the app look consistent" stops being a
/// change you can make.
class Spacing {
  Spacing._();

  /// 4 — hairline separation, icon-to-label.
  static const double xxs = 4;

  /// 8 — within a tight group.
  static const double xs = 8;

  /// 12 — between related rows.
  static const double sm = 12;

  /// 16 — the default. Screen gutters, card padding.
  static const double md = 16;

  /// 24 — between sections of a page.
  static const double lg = 24;

  /// 32 — major breaks.
  static const double xl = 32;

  /// 48 — above a page's primary action, empty-state breathing room.
  static const double xxl = 48;
}

class Radii {
  Radii._();

  static const Radius small = Radius.circular(8);
  static const Radius medium = Radius.circular(14);
  static const Radius large = Radius.circular(20);
  static const Radius pill = Radius.circular(999);

  static const BorderRadius cardShape = BorderRadius.all(medium);
  static const BorderRadius sheetShape =
      BorderRadius.vertical(top: Radius.circular(24));
  static const BorderRadius buttonShape = BorderRadius.all(pill);
}

class Motion {
  Motion._();

  /// Press feedback, ripples.
  static const Duration fast = Duration(milliseconds: 120);

  /// The default for anything the user initiated and is watching.
  static const Duration normal = Duration(milliseconds: 240);

  /// Page and sheet transitions.
  static const Duration slow = Duration(milliseconds: 360);

  /// Decelerating — right for things entering the screen.
  static const Curve enter = Curves.easeOutCubic;

  /// Accelerating — right for things leaving.
  static const Curve exit = Curves.easeInCubic;
}

/// Layout constraints that protect readability.
class Layout {
  Layout._();

  /// Maximum width for a column of prose.
  ///
  /// Long lines are measurably harder to read — the eye loses its place on the
  /// return sweep. Roughly 60–75 characters per line is the comfortable range,
  /// which lands near 680 logical pixels at this app's body size. On a phone
  /// this constraint never binds; on a tablet or a foldable it stops the
  /// devotional text from stretching into an unreadable 1000px ribbon.
  static const double readingMeasure = 680;

  /// Minimum tap target, per both Material and iOS guidance.
  static const double minTapTarget = 48;
}

/// Brand palette.
///
/// The two brand colours are carried over from the existing app. The additional
/// tones exist because two colours cannot express a full interface, and because
/// a colour that works on white usually fails on near-black.
class BrandColors {
  BrandColors._();

  // ---------------------------------------------------------------- brand

  /// Methodist deep blue. 11.3:1 on white — safe for text at any size.
  static const Color deepBlue = Color(0xFF2F366B);
  static const Color deepBlueDim = Color(0xFF1C2147);
  static const Color deepBlueTint = Color(0xFFE2E4F2);

  /// Light periwinkle, the dark-theme counterpart to [deepBlue].
  ///
  /// Material's dark themes invert tone: a dark brand colour cannot carry text
  /// on a dark surface, so the dark theme uses a light tone of the same hue.
  /// 10.3:1 on the dark surface.
  static const Color deepBlueLight = Color(0xFFB8BEF0);

  /// The original brand gold. Kept for light surfaces, where it reaches
  /// 4.5:1 on white — adequate, but only just.
  static const Color gold = Color(0xFF86754E);

  /// A darkened gold for text on light surfaces: 6.3:1 on white.
  static const Color goldDeep = Color(0xFF6E5F3E);

  /// A brightened gold for dark surfaces.
  ///
  /// The original #86754E manages only 4.4:1 against the old near-black
  /// background, which fails WCAG AA for body text. It was being used for
  /// section headings throughout the reader. This tone reaches 10.7:1.
  static const Color goldLight = Color(0xFFD9C38A);

  static const Color goldTint = Color(0xFFF5EFE0);

  // ---------------------------------------------------------------- surfaces

  /// Warm off-white for reading.
  ///
  /// Pure #FFFFFF behind long passages of text produces noticeably more glare,
  /// especially at night. A few percent of warmth reads as paper and costs
  /// nothing in contrast.
  static const Color paper = Color(0xFFFDFBF7);
  static const Color paperSunk = Color(0xFFF4F0E8);
  static const Color paperRaised = Color(0xFFFFFFFF);

  /// Dark surfaces, deliberately not #000000.
  ///
  /// The previous theme used #090707. True black makes Material's elevation
  /// tints invisible, so nothing on screen reads as raised, and on OLED panels
  /// it causes visible smearing as dark pixels switch. A very dark blue-grey
  /// keeps depth legible and looks less harsh at night.
  static const Color ink = Color(0xFF121319);
  static const Color inkRaised = Color(0xFF1B1D25);
  static const Color inkHigh = Color(0xFF252833);

  /// Warm near-white for text on dark surfaces.
  ///
  /// Pure white on near-black haloes — the glyph edges bloom. Pulling it down
  /// slightly and warming it keeps 14.5:1 contrast while reading more softly.
  static const Color inkOn = Color(0xFFE6E3DC);
  static const Color inkOnMuted = Color(0xFFA9A69F);

  static const Color slate = Color(0xFF1A1A1F);
  static const Color slateMuted = Color(0xFF5A5A63);

  // ---------------------------------------------------------------- semantic

  static const Color danger = Color(0xFF9C1A10);
  static const Color dangerLight = Color(0xFFFFB4AA);
  static const Color success = Color(0xFF1B6B3A);
  static const Color successLight = Color(0xFF8FD6A8);
  static const Color warning = Color(0xFF8A5A00);
  static const Color warningLight = Color(0xFFF2C14E);
}
