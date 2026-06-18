import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/meal_record.dart';
import '../models/person.dart';
import '../models/vendor_settings.dart';
import '../services/notification_service.dart';

/// Result of a bill computation over a date range.
class BillResult {
  /// Per-meal breakdown: meal -> (count, unitPrice, subtotal).
  final Map<MealType, BillLine> lines;
  final double total;

  /// How many billed orders were auto-filled (cutoff missed) and not yet
  /// verified by the vendor — surfaced so the bill flags unverified amounts.
  final int autoUnverifiedCount;

  const BillResult({
    required this.lines,
    required this.total,
    required this.autoUnverifiedCount,
  });
}

class BillLine {
  /// Total quantity of this meal delivered across the range.
  final int count;

  /// Of [count], how many are auto-filled and not yet verified.
  final int autoCount;
  final double unitPrice;
  const BillLine(this.count, this.autoCount, this.unitPrice);

  /// Quantity excluding unverified auto-fills.
  int get verifiedCount => count - autoCount;

  /// Full subtotal (counts everything).
  double get subtotal => count * unitPrice;

  /// Quantity that actually bills, given the include-unverified choice.
  int billable(bool includeUnverified) =>
      includeUnverified ? count : verifiedCount;

  double subtotalFor(bool includeUnverified) =>
      billable(includeUnverified) * unitPrice;
}

/// In-app store for people, daily delivery records, an activity log, per-day
/// notes and vendor settings, backed by shared_preferences.
///
/// Uses [ChangeNotifier] so screens can rebuild via [ListenableBuilder]
/// without any extra state-management package.
class TiffinStore extends ChangeNotifier {
  TiffinStore._();
  static final TiffinStore instance = TiffinStore._();

  static const _peopleKey = 'tiffin_people';
  static const _recordsKey = 'tiffin_records';
  static const _activityKey = 'tiffin_activity';
  static const _settingsKey = 'tiffin_settings';
  static const _notesKey = 'tiffin_notes';
  static const _themeKey = 'tiffin_thememode';

  final List<Person> _people = [];
  List<Person> get people => List.unmodifiable(_people);

  /// Current delivery state, keyed by [MealRecord.key].
  final Map<String, MealRecord> _records = {};

  /// Append-only change log (oldest first).
  final List<MealRecord> _activity = [];

  /// Per-day vendor notes, keyed by `'$personId|$date'`.
  final Map<String, String> _notes = {};

  VendorSettings _settings = const VendorSettings();
  VendorSettings get settings => _settings;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  bool _loaded = false;
  bool get loaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    _people.clear();
    final rawPeople = prefs.getString(_peopleKey);
    if (rawPeople != null && rawPeople.isNotEmpty) {
      try {
        _people.addAll(Person.decodeList(rawPeople));
      } catch (_) {
        // Corrupt data — start clean rather than crash.
      }
    }

    _records.clear();
    final rawRecords = prefs.getString(_recordsKey);
    if (rawRecords != null && rawRecords.isNotEmpty) {
      try {
        final list = jsonDecode(rawRecords) as List<dynamic>;
        for (final e in list) {
          final r = MealRecord.fromJson(e as Map<String, dynamic>);
          _records[r.key] = r;
        }
      } catch (_) {}
    }

    _activity.clear();
    final rawActivity = prefs.getString(_activityKey);
    if (rawActivity != null && rawActivity.isNotEmpty) {
      try {
        final list = jsonDecode(rawActivity) as List<dynamic>;
        _activity.addAll(
          list.map((e) => MealRecord.fromJson(e as Map<String, dynamic>)),
        );
      } catch (_) {}
    }

    _notes.clear();
    final rawNotes = prefs.getString(_notesKey);
    if (rawNotes != null && rawNotes.isNotEmpty) {
      try {
        (jsonDecode(rawNotes) as Map<String, dynamic>).forEach((k, v) {
          _notes[k] = v as String;
        });
      } catch (_) {}
    }

    final rawSettings = prefs.getString(_settingsKey);
    if (rawSettings != null && rawSettings.isNotEmpty) {
      try {
        _settings = VendorSettings.fromJson(
          jsonDecode(rawSettings) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final rawTheme = prefs.getString(_themeKey);
    if (rawTheme != null) {
      _themeMode = ThemeMode.values.firstWhere(
        (m) => m.name == rawTheme,
        orElse: () => ThemeMode.system,
      );
    }

    _loaded = true;
    // Fill in anything whose cutoff already passed today.
    ensureAutoMarks(DateTime.now());
    _syncReminders();
    notifyListeners();
  }

  Future<void> _persistPeople() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_peopleKey, Person.encodeList(_people));
  }

  Future<void> _persistRecords() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _recordsKey,
      jsonEncode(_records.values.map((r) => r.toJson()).toList()),
    );
    await prefs.setString(
      _activityKey,
      jsonEncode(_activity.map((r) => r.toJson()).toList()),
    );
  }

  Future<void> _persistNotes() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notesKey, jsonEncode(_notes));
  }

  Future<void> _persistSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(_settings.toJson()));
  }

  // ---- People (unchanged behaviour) ----------------------------------------

  Person? byId(String id) {
    for (final p in _people) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> addPerson(Person person) async {
    _people.add(person);
    _syncReminders();
    notifyListeners();
    await _persistPeople();
  }

  Future<void> updatePerson(Person person) async {
    final i = _people.indexWhere((p) => p.id == person.id);
    if (i == -1) return;
    _people[i] = person;
    _syncReminders();
    notifyListeners();
    await _persistPeople();
  }

  Future<void> removePerson(String id) async {
    _people.removeWhere((p) => p.id == id);
    _records.removeWhere((_, r) => r.personId == id);
    _activity.removeWhere((r) => r.personId == id);
    _notes.removeWhere((k, _) => k.startsWith('$id|'));
    _syncReminders();
    notifyListeners();
    await _persistPeople();
    await _persistRecords();
    await _persistNotes();
  }

  /// Simple unique id without pulling in an extra package.
  String newId() =>
      'p_${DateTime.now().microsecondsSinceEpoch}_${_people.length}';

  // ---- Daily delivery records ----------------------------------------------

  /// Date-only key, `yyyy-mm-dd`, in local time.
  static String dateKey(DateTime day) {
    final m = day.month.toString().padLeft(2, '0');
    final d = day.day.toString().padLeft(2, '0');
    return '${day.year}-$m-$d';
  }

  /// Whether [day] is in the future (delivery can't be recorded yet).
  static bool isFuture(DateTime day) {
    final now = DateTime.now();
    return DateTime(day.year, day.month, day.day)
        .isAfter(DateTime(now.year, now.month, now.day));
  }

  /// The meals [person] subscribes to, in [MealType] order.
  List<MealType> _subscribedMeals(Person person) =>
      MealType.values.where((t) => person.meals.any((m) => m.type == t)).toList();

  /// The current record for a given meal, or null if undecided.
  MealRecord? recordFor(String personId, DateTime day, MealType meal) =>
      _records[MealRecord.makeKey(personId, dateKey(day), meal)];

  /// Simple on/off toggle for the common single-tiffin case. Clears any named
  /// orders. Always clears the red (auto) flag and logs. Future days ignored.
  Future<void> setMealDelivered(
    String personId,
    DateTime day,
    MealType meal, {
    required bool delivered,
  }) =>
      _writeMeal(personId, day, meal,
          quantity: delivered ? 1 : 0, orders: const []);

  /// Set the EXTRA named tiffins for other people (the "multiple tiffins"
  /// sub-option). The main person's toggled tiffin counts as 1; extras add on
  /// top, so total quantity = 1 + sum(extra counts). Clears red and logs.
  Future<void> setMealExtras(
    String personId,
    DateTime day,
    MealType meal,
    List<TiffinOrder> extras,
  ) {
    final cleaned = extras.where((o) => o.count > 0).toList();
    final qty = 1 + cleaned.fold<int>(0, (s, o) => s + o.count);
    return _writeMeal(personId, day, meal, quantity: qty, orders: cleaned);
  }

  /// Verify an auto-filled meal without changing its quantity — just clears the
  /// red flag (re-writes it as a manual entry) and logs it.
  Future<void> confirm(String personId, DateTime day, MealType meal) async {
    final r = recordFor(personId, day, meal);
    if (r == null) return;
    await _writeMeal(personId, day, meal,
        quantity: r.quantity, orders: r.orders);
  }

  Future<void> _writeMeal(
    String personId,
    DateTime day,
    MealType meal, {
    required int quantity,
    required List<TiffinOrder> orders,
  }) async {
    if (isFuture(day)) return;
    final record = MealRecord(
      personId: personId,
      date: dateKey(day),
      meal: meal,
      quantity: quantity < 0 ? 0 : quantity,
      orders: orders,
      auto: false,
      updatedAt: DateTime.now(),
    );
    _records[record.key] = record;
    _activity.add(record);
    _syncReminders();
    notifyListeners();
    await _persistRecords();
  }

  /// Lazily fill in any meals whose cutoff has already passed on [day] but the
  /// vendor never set. Auto records are [quantity] = 1, [auto] = true (shown
  /// red until verified). Bounded by design — only called for days the vendor
  /// views and for days inside a bill range.
  void ensureAutoMarks(DateTime day) {
    final changed = _autoMarkDay(day);
    if (changed) {
      notifyListeners();
      _persistRecords();
    }
    // Reminder timing/counts drift with the clock even when nothing changed.
    _syncReminders();
  }

  /// Re-evaluate and reschedule reminders (e.g. on app resume).
  void refreshReminders() => _syncReminders();

  /// Core auto-mark for a single day. Returns whether anything changed.
  /// Does NOT notify/persist (callers batch that).
  bool _autoMarkDay(DateTime day) {
    final now = DateTime.now();
    final key = dateKey(day);
    final dayStart = DateTime(day.year, day.month, day.day);
    final todayStart = DateTime(now.year, now.month, now.day);

    // Future days never auto-mark.
    if (dayStart.isAfter(todayStart)) return false;

    final isToday = dayStart.isAtSameMomentAs(todayStart);
    final nowMinutes = now.hour * 60 + now.minute;

    var changed = false;
    for (final person in _people) {
      for (final meal in _subscribedMeals(person)) {
        final recordKey = MealRecord.makeKey(person.id, key, meal);
        if (_records.containsKey(recordKey)) continue;

        // For today, only mark meals whose cutoff already passed.
        final cutoffMin = _settings.cutoffMinFor(meal);
        if (isToday && nowMinutes < cutoffMin) continue;

        // Stamp the log with the meal's cutoff time on that day — not the
        // arbitrary moment the app happened to run this auto-mark.
        final cutoffTime = DateTime(
          day.year,
          day.month,
          day.day,
          cutoffMin ~/ 60,
          cutoffMin % 60,
        );

        final auto = MealRecord(
          personId: person.id,
          date: key,
          meal: meal,
          quantity: 1,
          auto: true,
          updatedAt: cutoffTime,
        );
        _records[recordKey] = auto;
        _activity.add(auto);
        changed = true;
      }
    }
    return changed;
  }

  // ---- Pre-cutoff reminders ------------------------------------------------

  /// Push the current reminder schedule to the OS. Cancels everything when
  /// reminders are off. Safe to call often — the service de-dupes by meal id.
  void _syncReminders() {
    if (!_settings.remindersEnabled) {
      NotificationService.instance.cancelAll();
      return;
    }
    NotificationService.instance.schedule(reminderPlan(DateTime.now()));
  }

  /// Build pre-cutoff reminders, one per person whose meal is still undecided,
  /// relative to [now]. Each meal's reminders fire
  /// [VendorSettings.reminderLeadMin] minutes before its cutoff. If today's
  /// slot has passed (or everyone's already set) the meal rolls to tomorrow,
  /// so there's always a standing reminder.
  List<MealReminder> reminderPlan(DateTime now) {
    final lead = _settings.reminderLeadMin;
    final today = DateTime(now.year, now.month, now.day);
    final plan = <MealReminder>[];

    for (final meal in MealType.values) {
      final subscribers =
          _people.where((p) => p.meals.any((m) => m.type == meal)).toList();
      if (subscribers.isEmpty) continue;

      final cutoffMin = _settings.cutoffMinFor(meal);
      final reminderMin = (cutoffMin - lead).clamp(0, 24 * 60 - 1);

      var targetDay = today;
      var fireAt = today.add(Duration(minutes: reminderMin));
      // Past today's slot → roll to tomorrow.
      if (!now.isBefore(fireAt)) {
        targetDay = today.add(const Duration(days: 1));
        fireAt = targetDay.add(Duration(minutes: reminderMin));
      }

      var pending = _pendingPeople(subscribers, targetDay, meal);
      // Everyone's set for today → schedule tomorrow's (all undecided again).
      if (pending.isEmpty && targetDay == today) {
        targetDay = today.add(const Duration(days: 1));
        fireAt = targetDay.add(Duration(minutes: reminderMin));
        pending = _pendingPeople(subscribers, targetDay, meal);
      }

      final cutoffAt = targetDay.add(Duration(minutes: cutoffMin));
      for (final person in pending) {
        plan.add(MealReminder(
          personId: person.id,
          personName: person.name,
          meal: meal,
          items: _itemsOf(person, meal),
          price: _priceOf(person, meal),
          fireAt: fireAt,
          cutoffAt: cutoffAt,
        ));
      }
    }
    return plan;
  }

  /// The [subscribers] with no decision recorded for [meal] on [day].
  List<Person> _pendingPeople(
          List<Person> subscribers, DateTime day, MealType meal) =>
      subscribers.where((p) => recordFor(p.id, day, meal) == null).toList();

  String _itemsOf(Person person, MealType meal) {
    for (final m in person.meals) {
      if (m.type == meal) return m.items;
    }
    return '';
  }

  /// Activity log for one person, newest first.
  List<MealRecord> activityFor(String personId, {DateTime? onDay}) {
    final dayKey = onDay == null ? null : dateKey(onDay);
    return _activity
        .where((r) =>
            r.personId == personId && (dayKey == null || r.date == dayKey))
        .toList()
        .reversed
        .toList();
  }

  /// Compute the bill for [personId] over the inclusive range [start]..[end].
  /// Auto-marks every past day in the range first so untouched days count.
  BillResult bill(String personId, DateTime start, DateTime end) {
    final person = byId(personId);
    if (person == null) {
      return const BillResult(lines: {}, total: 0, autoUnverifiedCount: 0);
    }

    final from = DateTime(start.year, start.month, start.day);
    final to = DateTime(end.year, end.month, end.day);

    var changed = false;
    final counts = <MealType, int>{};
    final autoCounts = <MealType, int>{};
    var autoUnverified = 0;

    for (var day = from;
        !day.isAfter(to);
        day = day.add(const Duration(days: 1))) {
      changed = _autoMarkDay(day) || changed;
      for (final meal in _subscribedMeals(person)) {
        final r = recordFor(personId, day, meal);
        if (r != null && r.quantity > 0) {
          counts[meal] = (counts[meal] ?? 0) + r.quantity;
          if (r.auto) {
            autoUnverified += r.quantity;
            autoCounts[meal] = (autoCounts[meal] ?? 0) + r.quantity;
          }
        }
      }
    }

    // NOTE: bill() runs inside a ListenableBuilder's build (BillScreen), so it
    // must not notifyListeners() here — that would mark a widget dirty mid-build.
    // The result is returned directly; just persist any auto-marks it created.
    if (changed) {
      _persistRecords();
    }

    final lines = <MealType, BillLine>{};
    double total = 0;
    for (final meal in _subscribedMeals(person)) {
      final count = counts[meal] ?? 0;
      final price = _priceOf(person, meal);
      lines[meal] = BillLine(count, autoCounts[meal] ?? 0, price);
      total += count * price;
    }

    return BillResult(
      lines: lines,
      total: total,
      autoUnverifiedCount: autoUnverified,
    );
  }

  double _priceOf(Person person, MealType meal) {
    for (final m in person.meals) {
      if (m.type == meal) return m.price;
    }
    return 0;
  }

  // ---- Per-day notes -------------------------------------------------------

  String noteFor(String personId, DateTime day) =>
      _notes['$personId|${dateKey(day)}'] ?? '';

  Future<void> setNote(String personId, DateTime day, String text) async {
    final k = '$personId|${dateKey(day)}';
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      _notes.remove(k);
    } else {
      _notes[k] = trimmed;
    }
    notifyListeners();
    await _persistNotes();
  }

  // ---- Settings ------------------------------------------------------------

  Future<void> updateSettings(VendorSettings settings) async {
    _settings = settings;
    _syncReminders();
    notifyListeners();
    await _persistSettings();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
  }
}
