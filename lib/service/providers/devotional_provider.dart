import 'package:flutter/foundation.dart';
import 'package:youth_guide/model/devotional.dart';
import 'package:youth_guide/service/repository/devotional_cache.dart';
import 'package:youth_guide/service/repository/devotional_repository.dart';

enum DevotionalLoadState { idle, loading, ready, failed }

/// Holds the devotional content for one or more years and hands it out by date.
///
/// Serves from memory first, then from the persistent local [DevotionalCache]
/// for instant offline startup, and refreshes from [DevotionalRepository].
class DevotionalProvider extends ChangeNotifier {
  DevotionalProvider({
    required DevotionalRepository repository,
    DevotionalCache? cache,
  })  : _repository = repository,
        _cache = cache;

  final DevotionalRepository _repository;
  final DevotionalCache? _cache;

  /// Cached content, keyed by year.
  final Map<int, List<Devotional>> _byYear = {};

  /// Cached edition metadata (title, theme, foreword), keyed by year.
  final Map<int, DevotionalYear> _yearInfo = {};

  /// Fast date lookup, keyed as yyyymmdd. A [DateTime] makes a poor map key
  /// because equality includes sub-second fields.
  final Map<int, Devotional> _byDate = {};

  DevotionalLoadState _state = DevotionalLoadState.idle;
  Object? _error;
  int _selectedYear = DateTime.now().year;
  List<int> _availableYears = const [];
  bool _initialFallbackTried = false;

  DevotionalLoadState get state => _state;
  Object? get error => _error;
  bool get isLoading => _state == DevotionalLoadState.loading;
  bool get hasFailed => _state == DevotionalLoadState.failed;

  int get selectedYear => _selectedYear;

  /// Edition metadata for the selected year, if loaded.
  DevotionalYear? get selectedYearInfo => _yearInfo[_selectedYear];

  /// Years with content, newest first.
  List<int> get availableYears {
    final union = <int>{..._availableYears, ..._byYear.keys, _selectedYear};
    return union.toList()..sort((a, b) => b.compareTo(a));
  }

  /// The selected year's devotionals in date order, or empty while loading.
  List<Devotional> get entries => _byYear[_selectedYear] ?? const [];

  /// Whether the selected year is fully present.
  bool get isYearComplete {
    final expected =
        DateTime(_selectedYear, 12, 31).difference(DateTime(_selectedYear, 1, 1)).inDays + 1;
    return entries.length >= expected;
  }

  static int _key(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  /// The devotional for a given calendar day, or null if there isn't one.
  Devotional? forDate(DateTime date) => _byDate[_key(date)];

  /// Today's devotional, if the content covers today.
  Devotional? get today => forDate(DateTime.now());

  /// Position of [date] within [entries], or -1.
  int indexOfDate(DateTime date) {
    final k = _key(date);
    final list = entries;
    for (var i = 0; i < list.length; i++) {
      if (_key(list[i].date) == k) return i;
    }
    return -1;
  }

  /// The index to open the reader at for [date]: that day if present, otherwise
  /// the nearest earlier day, otherwise the first entry.
  int nearestIndexFor(DateTime date) {
    final exact = indexOfDate(date);
    if (exact >= 0) return exact;

    final list = entries;
    if (list.isEmpty) return 0;

    var best = 0;
    for (var i = 0; i < list.length; i++) {
      if (!list[i].date.isAfter(date)) best = i;
    }
    return best;
  }

  void _storeYear(int year, List<Devotional> list) {
    _byYear[year] = list;
    for (final d in list) {
      _byDate[_key(d.date)] = d;
    }
  }

  /// Loads [year], serving from memory/disk cache first and refreshing from the
  /// repository. When [year] is omitted on initial launch and the current year
  /// has no published content yet, falls back to the newest published year.
  Future<void> load({int? year, bool force = false}) async {
    final isImplicitDefault = year == null;
    final target = year ?? _selectedYear;
    _selectedYear = target;

    if (!force && _byYear.containsKey(target)) {
      _state = DevotionalLoadState.ready;
      notifyListeners();
      return;
    }

    // Hydrate from local cache before hitting the network so offline launches
    // open straight into the devotional with zero spinner delay.
    var servedFromCache = false;
    if (!force && _cache != null) {
      final cachedYears = await _cache.readAvailableYears();
      if (cachedYears != null && cachedYears.isNotEmpty) {
        _availableYears = cachedYears;
      }
      final cached = await _cache.readYear(target);
      if (cached != null && cached.isNotEmpty) {
        _storeYear(target, cached);
        _state = DevotionalLoadState.ready;
        servedFromCache = true;
        notifyListeners();
      }
      final cachedInfo = await _cache.readYearInfo(target);
      if (cachedInfo != null) {
        _yearInfo[target] = cachedInfo;
      }
    }

    if (!servedFromCache) {
      _state = DevotionalLoadState.loading;
      _error = null;
      notifyListeners();
    }

    try {
      final fetched = await _repository.fetchYear(target);

      // If the default current year has no published entries yet, look up which
      // years are published (e.g. an upcoming 2027 edition or last year's) so
      // readers never land on a dead empty screen when content exists.
      if (fetched.isEmpty &&
          isImplicitDefault &&
          !force &&
          !_initialFallbackTried) {
        _initialFallbackTried = true;
        final years = await _repository.fetchAvailableYears();
        if (years.isNotEmpty) {
          _availableYears = years;
          await _cache?.writeAvailableYears(years);
          if (!years.contains(target)) {
            final fallbackYear = years.first;
            _selectedYear = fallbackYear;
            final fallbackEntries = await _repository.fetchYear(fallbackYear);
            _storeYear(fallbackYear, fallbackEntries);
            if (fallbackEntries.isNotEmpty) {
              await _cache?.writeYear(fallbackYear, fallbackEntries);
            }
            await _refreshYearInfo(fallbackYear);
            _state = DevotionalLoadState.ready;
            notifyListeners();
            return;
          }
        }
      }

      _storeYear(target, fetched);
      if (fetched.isNotEmpty) {
        await _cache?.writeYear(target, fetched);
      }
      await _refreshYearInfo(target);
      _state = DevotionalLoadState.ready;
    } catch (e, stack) {
      debugPrint('failed to load devotionals for $target: $e\n$stack');
      if (!servedFromCache) {
        // Offline fallback: if we couldn't reach the network for the default
        // year, check if another cached year is available locally.
        if (isImplicitDefault && _cache != null && _availableYears.isNotEmpty) {
          for (final cachedYear in _availableYears) {
            final cached = await _cache.readYear(cachedYear);
            if (cached != null && cached.isNotEmpty) {
              _selectedYear = cachedYear;
              _storeYear(cachedYear, cached);
              _state = DevotionalLoadState.ready;
              notifyListeners();
              return;
            }
          }
        }
        _error = e;
        _state = DevotionalLoadState.failed;
      }
    }
    notifyListeners();
  }

  Future<void> _refreshYearInfo(int year) async {
    try {
      final info = await _repository.fetchYearInfo(year);
      if (info != null) {
        _yearInfo[year] = info;
        await _cache?.writeYearInfo(info);
      }
    } catch (e) {
      debugPrint('failed to load year metadata for $year: $e');
    }
  }

  /// Ensures edition metadata (including the foreword) is loaded for [year].
  Future<DevotionalYear?> loadYearInfo({int? year}) async {
    final target = year ?? _selectedYear;
    if (_yearInfo.containsKey(target)) return _yearInfo[target];

    final cached = await _cache?.readYearInfo(target);
    if (cached != null) {
      _yearInfo[target] = cached;
      notifyListeners();
    }

    await _refreshYearInfo(target);
    notifyListeners();
    return _yearInfo[target];
  }

  /// Discovers which years have content, for the year switcher.
  Future<void> loadAvailableYears() async {
    try {
      final years = await _repository.fetchAvailableYears();
      _availableYears = years;
      if (years.isNotEmpty) {
        await _cache?.writeAvailableYears(years);
        if (!years.contains(_selectedYear)) {
          _selectedYear = years.first;
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('failed to list devotional years: $e');
      final cached = await _cache?.readAvailableYears();
      if (cached != null && cached.isNotEmpty) {
        _availableYears = cached;
        notifyListeners();
      }
    }
  }

  /// Switches year, loading it if it isn't cached. No-op if already selected.
  Future<void> selectYear(int year) async {
    if (year == _selectedYear && _byYear.containsKey(year)) return;
    await load(year: year);
  }

  /// Drops caches and refetches the selected year — for pull-to-refresh.
  Future<void> refresh() => load(force: true);
}
