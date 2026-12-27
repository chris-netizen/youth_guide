import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/service/api_service.dart';
import 'package:youth_guide/service/notifications/reminder_service.dart';
import 'package:youth_guide/service/providers/devotional_provider.dart';
import 'package:youth_guide/service/repository/devotional_cache.dart';
import 'package:youth_guide/service/repository/devotional_repository.dart';

/// A repository that serves fixed content and counts how often it was asked.
///
/// The call count is the point: the bug this provider exists to fix was a
/// Firestore query issued from inside `build()`, so "how many times did we
/// fetch?" is the behaviour worth asserting.
class _FakeRepository implements DevotionalRepository {
  _FakeRepository(
    this.entries, {
    this.years = const [2027],
    this.yearInfos = const {},
  });

  final List<Devotional> entries;
  final List<int> years;
  final Map<int, DevotionalYear> yearInfos;

  int fetchYearCalls = 0;
  int fetchYearsCalls = 0;

  @override
  Future<List<Devotional>> fetchYear(int year) async {
    fetchYearCalls++;
    return entries.where((e) => e.year == year).toList();
  }

  @override
  Future<List<int>> fetchAvailableYears() async {
    fetchYearsCalls++;
    return years;
  }

  @override
  Future<DevotionalYear?> fetchYearInfo(int year) async => yearInfos[year];
}

Devotional _entry(DateTime date, {String topic = 'Topic'}) => Devotional(
      id: date.toIso8601String(),
      date: date,
      topic: topic,
      scriptureRef: 'ACTS 4:8-13',
      message: 'Message body.',
    );

void main() {
  group('Devotional', () {
    test('dayOfYear is 1 on 1 January and 365 on 31 December', () {
      expect(_entry(DateTime(2027, 1, 1)).dayOfYear, 1);
      expect(_entry(DateTime(2027, 12, 31)).dayOfYear, 365);
    });

    test('dayOfYear accounts for a leap year', () {
      // 2028 is a leap year; 2027 is not. The source document numbered 2027 as
      // though February had 29 days, so this distinction matters.
      expect(_entry(DateTime(2028, 12, 31)).dayOfYear, 366);
    });

    test('long date formatting uses the right ordinal suffix', () {
      String formatted(int day) =>
          _entry(DateTime(2027, 1, day)).longFormattedDate;

      expect(formatted(1), 'Friday, 1st January 2027');
      expect(formatted(2), 'Saturday, 2nd January 2027');
      expect(formatted(3), 'Sunday, 3rd January 2027');
      expect(formatted(4), 'Monday, 4th January 2027');

      // The teens are the case a naive `day % 10` gets wrong.
      expect(formatted(11), contains('11th'));
      expect(formatted(12), contains('12th'));
      expect(formatted(13), contains('13th'));

      expect(formatted(21), contains('21st'));
      expect(formatted(22), contains('22nd'));
      expect(formatted(23), contains('23rd'));
    });

    test('1 January 2027 really is a Friday', () {
      // Weekday validation is how the importer will catch mislabelled dates, so
      // it is worth pinning that the calendar agrees with the document here.
      expect(DateTime(2027, 1, 1).weekday, DateTime.friday);
    });

    test('fromJson reads a Postgres date row', () {
      final d = Devotional.fromJson({
        'id': 'abc',
        'entry_date': '2027-03-04',
        'topic': 'Trust',
        'scripture_ref': 'PSALM 23:1-6',
        'memory_verse': 'The Lord is my shepherd',
        'memory_verse_ref': 'PSALM 23:1',
        'message': 'Body.',
        'prayer': 'Amen.',
        'wisdom_shot': 'Be still.',
      });

      expect(d.date, DateTime(2027, 3, 4));
      expect(d.topic, 'Trust');
      expect(d.memoryVerseRef, 'PSALM 23:1');
      expect(d.year, 2027);
    });

    test('fromJson rejects a row with no date instead of defaulting', () {
      expect(
        () => Devotional.fromJson({'topic': 'x', 'message': 'y'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('fromJson turns blank optional fields into null', () {
      final d = Devotional.fromJson({
        'entry_date': '2027-01-01',
        'topic': 'T',
        'scripture_ref': 'R',
        'message': 'M',
        'prayer': '   ',
        'wisdom_shot': '',
      });

      expect(d.prayer, isNull);
      expect(d.wisdomShot, isNull);
    });

    test('dateFromUtcComponents keeps the authored day across timezones', () {
      // A devotional authored as 1 January, stored as UTC midnight. Reading it
      // with toLocal() in any timezone behind UTC yields 31 December; taking
      // the UTC components keeps the day the editor typed.
      final instant = DateTime.utc(2027, 1, 1, 0, 0);
      expect(Devotional.dateFromUtcComponents(instant), DateTime(2027, 1, 1));
    });

    test('toJson round-trips through fromJson', () {
      final original = _entry(DateTime(2027, 6, 15), topic: 'Round trip');
      final restored = Devotional.fromJson(original.toJson());

      expect(restored.date, original.date);
      expect(restored.topic, original.topic);
      expect(restored.scriptureRef, original.scriptureRef);
    });
  });

  group('DevotionalYear', () {
    test('daysInYear is derived, not assumed', () {
      expect(const DevotionalYear(year: 2027, title: '').daysInYear, 365);
      expect(const DevotionalYear(year: 2028, title: '').daysInYear, 366);
    });

    test('a year is incomplete when entries are missing', () {
      const short = DevotionalYear(year: 2027, title: '', entryCount: 364);
      const full = DevotionalYear(year: 2027, title: '', entryCount: 365);

      expect(short.isComplete, isFalse);
      expect(full.isComplete, isTrue);
    });
  });

  group('ScriptureReference', () {
    test('parses a single verse', () {
      final r = ScriptureReference.tryParse('ACTS 4:13')!;
      expect(r.book, 'ACTS');
      expect(r.chapter, 4);
      expect(r.firstVerse, 13);
      expect(r.lastVerse, 13);
      expect(r.isRange, isFalse);
    });

    test('parses a verse range', () {
      // The case the previous parser got wrong: it ran int.tryParse('8-13'),
      // got null, fell back to 1, and returned Acts 4:1 as though it were the
      // passage asked for. Every TEXT: field in the document is a range.
      final r = ScriptureReference.tryParse('ACTS 4:8-13')!;
      expect(r.chapter, 4);
      expect(r.firstVerse, 8);
      expect(r.lastVerse, 13);
      expect(r.isRange, isTrue);
    });

    test('parses a numbered book', () {
      final r = ScriptureReference.tryParse('1 JOHN 2:1')!;
      expect(r.book, '1 JOHN');
      expect(r.chapter, 2);
      expect(r.firstVerse, 1);
    });

    test('parses a multi-word book name', () {
      final r = ScriptureReference.tryParse('SONG OF SOLOMON 2:1')!;
      expect(r.book, 'SONG OF SOLOMON');
      expect(r.chapter, 2);
    });

    test('strips an abbreviating full stop', () {
      final r = ScriptureReference.tryParse('DAN. 3:9')!;
      expect(r.book, 'DAN');
      expect(r.chapter, 3);
      expect(r.firstVerse, 9);
    });

    test('handles an en-dash range', () {
      final r = ScriptureReference.tryParse('ROMANS 8:28–39')!;
      expect(r.firstVerse, 28);
      expect(r.lastVerse, 39);
    });

    test('treats a backwards range as a single verse', () {
      final r = ScriptureReference.tryParse('ACTS 4:13-8')!;
      expect(r.firstVerse, 13);
      expect(r.lastVerse, 13);
    });

    test('returns null rather than guessing', () {
      expect(ScriptureReference.tryParse(null), isNull);
      expect(ScriptureReference.tryParse(''), isNull);
      expect(ScriptureReference.tryParse('not a reference'), isNull);
      expect(ScriptureReference.tryParse('ACTS 4'), isNull);
    });
  });

  group('DevotionalProvider', () {
    late List<Devotional> content;

    setUp(() {
      content = [
        _entry(DateTime(2027, 1, 1), topic: 'Day one'),
        _entry(DateTime(2027, 1, 2), topic: 'Day two'),
        // 3 January deliberately absent, to stand in for a gap in the data.
        _entry(DateTime(2027, 1, 4), topic: 'Day four'),
      ];
    });

    test('fetches a year once and then serves it from cache', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);

      await provider.load(year: 2027);
      await provider.load(year: 2027);
      await provider.load(year: 2027);

      expect(repo.fetchYearCalls, 1);
      expect(provider.entries, hasLength(3));
      expect(provider.state, DevotionalLoadState.ready);
    });

    test('refresh forces a refetch', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);

      await provider.load(year: 2027);
      await provider.refresh();

      expect(repo.fetchYearCalls, 2);
    });

    test('forDate finds a day and reports a gap as null', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);
      await provider.load(year: 2027);

      expect(provider.forDate(DateTime(2027, 1, 2))?.topic, 'Day two');
      expect(provider.forDate(DateTime(2027, 1, 3)), isNull);
    });

    test('forDate ignores the time of day', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);
      await provider.load(year: 2027);

      expect(
        provider.forDate(DateTime(2027, 1, 2, 23, 59, 59))?.topic,
        'Day two',
      );
    });

    test('indexOfDate returns the list position, not the day of year', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);
      await provider.load(year: 2027);

      // 4 January is day-of-year 4 but sits at index 2, because 3 January is
      // missing. The old screen used `dayOfYear - 1` and would have opened the
      // wrong devotional here.
      expect(provider.indexOfDate(DateTime(2027, 1, 4)), 2);
      expect(provider.indexOfDate(DateTime(2027, 1, 3)), -1);
    });

    test('nearestIndexFor falls back to the closest earlier day', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);
      await provider.load(year: 2027);

      // 3 January is missing, so it should land on 2 January at index 1.
      expect(provider.nearestIndexFor(DateTime(2027, 1, 3)), 1);
      // Before the first entry, land on the first.
      expect(provider.nearestIndexFor(DateTime(2026, 12, 25)), 0);
      // After the last entry, land on the last.
      expect(provider.nearestIndexFor(DateTime(2027, 12, 31)), 2);
    });

    test('a failed fetch is reported, not thrown', () async {
      final provider = DevotionalProvider(repository: _ThrowingRepository());

      await provider.load(year: 2027);

      expect(provider.hasFailed, isTrue);
      expect(provider.entries, isEmpty);
      expect(provider.error, isNotNull);
    });

    test('availableYears includes loaded years before discovery runs', () async {
      final repo = _FakeRepository(content, years: [2027, 2026, 2025]);
      final provider = DevotionalProvider(repository: repo);

      await provider.load(year: 2027);
      // The switcher has something to show without paying for a second query.
      expect(provider.availableYears, contains(2027));
      expect(repo.fetchYearsCalls, 0);

      await provider.loadAvailableYears();
      expect(provider.availableYears, [2027, 2026, 2025]);
      expect(repo.fetchYearsCalls, 1);
    });

    test('availableYears is sorted newest first', () async {
      final repo = _FakeRepository(content, years: [2025, 2027, 2026]);
      final provider = DevotionalProvider(repository: repo);

      await provider.loadAvailableYears();

      expect(provider.availableYears, [2027, 2026, 2025]);
    });

    test('selectYear switches and loads the new year', () async {
      final repo = _FakeRepository([
        ...content,
        _entry(DateTime(2026, 5, 1), topic: 'Older year'),
      ]);
      final provider = DevotionalProvider(repository: repo);

      await provider.load(year: 2027);
      await provider.selectYear(2026);

      expect(provider.selectedYear, 2026);
      expect(provider.entries.single.topic, 'Older year');
      expect(repo.fetchYearCalls, 2);

      // Switching back is served from cache.
      await provider.selectYear(2027);
      expect(repo.fetchYearCalls, 2);
    });

    test('isYearComplete is false for a partial year', () async {
      final repo = _FakeRepository(content);
      final provider = DevotionalProvider(repository: repo);
      await provider.load(year: 2027);

      expect(provider.isYearComplete, isFalse);
    });

    test('persists fetched devotionals and serves them offline on restart', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      final cache = SharedPrefsDevotionalCache();
      final online = DevotionalProvider(
        repository: _FakeRepository(
          content,
          yearInfos: {
            2027: const DevotionalYear(
              year: 2027,
              title: '2027 Young Mind Reflection',
              annualTheme: 'Rooted in Grace',
              foreword: 'Welcome to 2027.',
            ),
          },
        ),
        cache: cache,
      );
      await online.load(year: 2027);

      // Simulate a fresh cold start with no network connectivity.
      final offline = DevotionalProvider(
        repository: _ThrowingRepository(),
        cache: cache,
      );
      await offline.load(year: 2027);

      expect(offline.hasFailed, isFalse);
      expect(offline.entries, hasLength(3));
      expect(offline.entries.first.topic, 'Day one');
      expect(offline.selectedYearInfo?.foreword, 'Welcome to 2027.');
    });

    test('falls back to newest published year when current year has no content', () async {
      final repo = _FakeRepository(content, years: [2027]);
      final provider = DevotionalProvider(repository: repo);

      // Explicit default load() checks DateTime.now().year; if empty, switches to 2027.
      await provider.load();

      expect(provider.selectedYear, 2027);
      expect(provider.entries, hasLength(3));
    });
  });

  group('DevotionalReminderService.buildSchedule', () {
    const morning = TimeOfDay(hour: 6, minute: 30);
    const evening = TimeOfDay(hour: 20, minute: 30);

    test('schedules at most twice per day (morning + night) when unread', () {
      final jan1 = _entry(DateTime(2027, 1, 1), topic: 'New Beginnings');
      final items = DevotionalReminderService.buildSchedule(
        now: DateTime(2027, 1, 1, 5, 0),
        morningTime: morning,
        eveningTime: evening,
        lastReadDateKey: null,
        devotionalForDate: (d) =>
            d.year == 2027 && d.month == 1 && d.day == 1 ? jan1 : null,
        days: 1,
      );

      expect(items, hasLength(2));
      expect(items[0].isEvening, isFalse);
      expect(items[0].scheduledAt, DateTime(2027, 1, 1, 6, 30));
      expect(items[0].title, contains('New Beginnings'));
      expect(items[0].payload, 'devotional:2027-01-01');

      expect(items[1].isEvening, isTrue);
      expect(items[1].scheduledAt, DateTime(2027, 1, 1, 20, 30));
    });

    test('skips tonight follow-up once today is already read', () {
      final items = DevotionalReminderService.buildSchedule(
        now: DateTime(2027, 1, 1, 8, 0),
        morningTime: morning,
        eveningTime: evening,
        lastReadDateKey: '2027-01-01',
        devotionalForDate: (_) => null,
        days: 2,
      );

      // Nothing left for Jan 1; Jan 2 still gets both morning & night.
      expect(items.where((i) => i.payload == 'devotional:2027-01-01'), isEmpty);
      expect(items.where((i) => i.payload == 'devotional:2027-01-02'), hasLength(2));
    });

    test('after morning passes unread, only tonight follow-up remains for today', () {
      final items = DevotionalReminderService.buildSchedule(
        now: DateTime(2027, 1, 1, 10, 0),
        morningTime: morning,
        eveningTime: evening,
        lastReadDateKey: null,
        devotionalForDate: (_) => null,
        days: 1,
      );

      expect(items, hasLength(1));
      expect(items.single.isEvening, isTrue);
      expect(items.single.scheduledAt, DateTime(2027, 1, 1, 20, 30));
    });
  });
}

class _ThrowingRepository implements DevotionalRepository {
  @override
  Future<List<Devotional>> fetchYear(int year) async =>
      throw StateError('network down');

  @override
  Future<List<int>> fetchAvailableYears() async =>
      throw StateError('network down');

  @override
  Future<DevotionalYear?> fetchYearInfo(int year) async =>
      throw StateError('network down');
}
