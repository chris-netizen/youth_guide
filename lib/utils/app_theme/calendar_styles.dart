import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

/// Styles for the `table_calendar` widget, derived from the app theme.
///
/// `table_calendar` predates Material 3 and does not read `Theme.of(context)`
/// for most of its appearance, so it has to be told. The point of this file is
/// that it is told *once*, from the theme, rather than each screen rebuilding
/// the styles out of `isDarkMode` ternaries — which is what the calendar screen
/// used to do across about fifty lines.
class CalendarStyles {
  CalendarStyles._();

  static CalendarStyle body(ThemeData theme) {
    final cs = theme.colorScheme;
    final text = theme.textTheme;

    return CalendarStyle(
      cellMargin: const EdgeInsets.all(Spacing.xxs),
      // Hiding days that belong to the adjacent month removes a row of
      // ambiguous, tappable dates that lead nowhere.
      outsideDaysVisible: false,

      defaultTextStyle: text.bodyMedium!.copyWith(color: cs.onSurface),
      weekendTextStyle: text.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
      disabledTextStyle: text.bodyMedium!.copyWith(
        color: cs.onSurfaceVariant.withValues(alpha: 0.38),
      ),

      // Today is outlined, not filled. Filling it competes with the selected
      // day for attention, and the two were nearly the same colour before.
      todayDecoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.transparent,
        border: Border.all(color: cs.primary, width: 1.5),
      ),
      todayTextStyle: text.bodyMedium!.copyWith(
        color: cs.primary,
        fontWeight: FontWeight.w700,
      ),

      selectedDecoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primary,
      ),
      selectedTextStyle: text.bodyMedium!.copyWith(
        color: cs.onPrimary,
        fontWeight: FontWeight.w700,
      ),

      // A small dot under days that actually have a devotional, so the user can
      // see at a glance where content exists instead of tapping to find out.
      markerDecoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.secondary,
      ),
      markersMaxCount: 1,
      markerSize: 5,
      markersAlignment: Alignment.bottomCenter,
      markerMargin: const EdgeInsets.only(top: 6),
    );
  }

  static HeaderStyle header(ThemeData theme) {
    final cs = theme.colorScheme;

    return HeaderStyle(
      titleTextStyle: theme.textTheme.titleMedium!,
      formatButtonVisible: false,
      titleCentered: true,
      headerPadding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      leftChevronIcon: Icon(Icons.chevron_left, color: cs.onSurfaceVariant),
      rightChevronIcon: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
      leftChevronMargin: const EdgeInsets.only(left: Spacing.xs),
      rightChevronMargin: const EdgeInsets.only(right: Spacing.xs),
    );
  }

  static DaysOfWeekStyle daysOfWeek(ThemeData theme) {
    final cs = theme.colorScheme;
    final label = theme.textTheme.labelSmall!.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
    );

    return DaysOfWeekStyle(
      weekdayStyle: label.copyWith(color: cs.onSurfaceVariant),
      // Weekends are tinted rather than coloured red. The old light theme used
      // a dark red that read as an error state.
      weekendStyle: label.copyWith(color: cs.secondary),
    );
  }
}
