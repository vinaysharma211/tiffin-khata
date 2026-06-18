import 'package:flutter/material.dart';

import '../models/meal_record.dart';
import '../models/person.dart';
import '../store/tiffin_store.dart';
import 'day_detail_screen.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December'
];

/// Month calendar for one person. Each day shows a dot per subscribed meal;
/// a red dot flags an auto-filled meal the vendor hasn't verified. Tap a day
/// to set quantities, add a note, and see that day's activity log.
class DailyTrackerScreen extends StatefulWidget {
  final String personId;
  const DailyTrackerScreen({super.key, required this.personId});

  @override
  State<DailyTrackerScreen> createState() => _DailyTrackerScreenState();
}

class _DailyTrackerScreenState extends State<DailyTrackerScreen> {
  late DateTime _month; // first day of the visible month

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoMarkMonth());
  }

  void _autoMarkMonth() {
    final store = TiffinStore.instance;
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    for (var d = 1; d <= days; d++) {
      store.ensureAutoMarks(DateTime(_month.year, _month.month, d));
    }
  }

  void _changeMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta, 1));
    _autoMarkMonth();
  }

  @override
  Widget build(BuildContext context) {
    final store = TiffinStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final person = store.byId(widget.personId);
        if (person == null) {
          return const Scaffold(body: Center(child: Text('Person not found')));
        }
        final meals = MealType.values
            .where((t) => person.meals.any((m) => m.type == t))
            .toList();
        return Scaffold(
          appBar: AppBar(title: Text(person.name)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      _monthHeader(context),
                      const SizedBox(height: 8),
                      _weekdayHeader(context),
                      const SizedBox(height: 4),
                      _grid(context, store, person, meals),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _legend(context),
            ],
          ),
        );
      },
    );
  }

  Widget _monthHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton.filledTonal(
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _changeMonth(-1),
        ),
        Text(
          '${_monthNames[_month.month - 1]} ${_month.year}',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        IconButton.filledTonal(
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _changeMonth(1),
        ),
      ],
    );
  }

  Widget _weekdayHeader(BuildContext context) {
    const labels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final l in labels)
          Expanded(
            child: Center(
              child: Text(
                l,
                style: TextStyle(
                    color: scheme.outline,
                    fontWeight: FontWeight.w600,
                    fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }

  Widget _grid(
    BuildContext context,
    TiffinStore store,
    Person person,
    List<MealType> meals,
  ) {
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final leading = _month.weekday % 7; // Sunday = 0
    final cells = leading + daysInMonth;
    final today = DateUtils.dateOnly(DateTime.now());

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 0.82,
      ),
      itemCount: cells,
      itemBuilder: (context, i) {
        if (i < leading) return const SizedBox.shrink();
        final day = DateTime(_month.year, _month.month, i - leading + 1);
        return _dayCell(context, store, person, meals, day, today);
      },
    );
  }

  Widget _dayCell(
    BuildContext context,
    TiffinStore store,
    Person person,
    List<MealType> meals,
    DateTime day,
    DateTime today,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = DateUtils.isSameDay(day, today);
    final isFuture = TiffinStore.isFuture(day);
    final hasNote = store.noteFor(person.id, day).isNotEmpty;

    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: InkWell(
        onTap: () => _openDay(context, person.id, day),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: isToday ? scheme.primary : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  fontWeight: isToday ? FontWeight.bold : FontWeight.w500,
                  fontSize: 13,
                  color: isToday
                      ? scheme.onPrimary
                      : (isFuture ? scheme.outline : scheme.onSurface),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 7,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final meal in meals)
                      _dot(context, store.recordFor(person.id, day, meal),
                          isFuture, isToday),
                  ],
                ),
              ),
              if (hasNote)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isToday ? scheme.onPrimary : scheme.outline,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(BuildContext context, MealRecord? r, bool isFuture, bool isToday) {
    final scheme = Theme.of(context).colorScheme;
    Color color;
    if (isFuture || r == null) {
      color = (isToday ? scheme.onPrimary : scheme.outline).withValues(alpha: 0.35);
    } else if (r.quantity == 0) {
      color = (isToday ? scheme.onPrimary : scheme.outline).withValues(alpha: 0.6);
    } else if (r.auto) {
      color = isToday ? scheme.onPrimary : scheme.error;
    } else {
      color = isToday ? scheme.onPrimary : scheme.primary;
    }
    return Container(
      width: 6,
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  Widget _legend(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(Color c, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 18,
          runSpacing: 10,
          children: [
            item(scheme.primary, 'Delivered'),
            item(scheme.error, 'Forgot — verify'),
            item(scheme.outline.withValues(alpha: 0.6), 'Skipped'),
          ],
        ),
      ),
    );
  }

  void _openDay(BuildContext context, String personId, DateTime day) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DayDetailScreen(personId: personId, day: day),
      ),
    );
  }
}
