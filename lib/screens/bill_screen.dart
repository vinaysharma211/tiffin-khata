import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../meal_icons.dart';
import '../models/meal_record.dart';
import '../models/person.dart';
import '../services/bill_pdf.dart';
import '../store/tiffin_store.dart';
import 'day_detail_screen.dart';

const _weekdayAbbr = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _monthAbbr = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

/// Pick a date range and show the auto-generated bill for one person.
class BillScreen extends StatefulWidget {
  final String personId;
  const BillScreen({super.key, required this.personId});

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  DateTimeRange? _range;

  /// Whether auto-filled (unverified) tiffins count toward the total.
  bool _includeUnverified = true;

  /// When set, the daily detail shows only this meal.
  MealType? _mealFilter;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: DateTime(now.year, now.month, now.day),
    );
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
        final range = _range!;
        final result = store.bill(widget.personId, range.start, range.end);
        final days = range.end.difference(range.start).inDays + 1;
        final hasOrders = result.lines.values.any((l) => l.count > 0);
        final total = result.lines.values
            .fold<double>(0, (s, l) => s + l.subtotalFor(_includeUnverified));
        // Drop a filter that no longer applies to this range.
        final meals = MealType.values
            .where((t) => result.lines.containsKey(t))
            .toList();
        return Scaffold(
          appBar: AppBar(
            title: Text('Bill · ${person.name}'),
            actions: [
              IconButton(
                icon: const Icon(Icons.ios_share_rounded),
                tooltip: 'Share PDF',
                onPressed: hasOrders
                    ? () => _sharePdf(person, range, result)
                    : () => _toast('Nothing to bill for this period.'),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _rangeSelector(context, range, days),
              const SizedBox(height: 20),
              if (!hasOrders)
                _zeroState(context)
              else ...[
                _sectionLabel(context, 'BREAKDOWN'),
                const SizedBox(height: 4),
                Text('Tap a meal to see its days below.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.outline)),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      for (final meal in meals)
                        _line(context, meal, result.lines[meal]!),
                    ],
                  ),
                ),
                if (result.autoUnverifiedCount > 0) ...[
                  const SizedBox(height: 12),
                  _includeToggle(context, result.autoUnverifiedCount),
                ],
                const SizedBox(height: 16),
                _totalCard(context, total),
              ],
              const SizedBox(height: 24),
              _sectionLabel(context, 'DAILY DETAIL'),
              const SizedBox(height: 8),
              if (meals.length > 1) _mealFilterChips(context, meals),
              if (meals.length > 1) const SizedBox(height: 8),
              ..._dayTiles(context, person, range),
            ],
          ),
        );
      },
    );
  }

  Widget _rangeSelector(BuildContext context, DateTimeRange range, int days) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: _pickRange,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(Icons.date_range_rounded,
                    color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_fmt(range.start)} — ${_fmt(range.end)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15)),
                    Text('$days day${days == 1 ? '' : 's'}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.outline)),
                  ],
                ),
              ),
              TextButton(onPressed: _pickRange, child: const Text('Change')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) => Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.outline, letterSpacing: 1),
      );

  Widget _line(BuildContext context, MealType meal, BillLine line) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _mealFilter == meal;
    final billable = line.billable(_includeUnverified);
    return InkWell(
      onTap: () => setState(
          () => _mealFilter = selected ? null : meal),
      child: Container(
        color: selected ? scheme.primary.withValues(alpha: 0.06) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(meal.icon, size: 24, color: scheme.onSurfaceVariant),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(meal.label,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (line.autoCount > 0) ...[
                        const SizedBox(width: 8),
                        _unverifiedBadge(context, line.autoCount),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text('$billable × ₹${_money(line.unitPrice)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.outline)),
                ],
              ),
            ),
            Text(
              '₹${_money(line.subtotalFor(_includeUnverified))}',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Icon(selected ? Icons.expand_less : Icons.chevron_right,
                size: 18, color: scheme.outline),
          ],
        ),
      ),
    );
  }

  Widget _unverifiedBadge(BuildContext context, int count) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.priority_high_rounded,
              size: 12, color: scheme.onErrorContainer),
          const SizedBox(width: 2),
          Text('$count unverified',
              style: TextStyle(
                  color: scheme.onErrorContainer,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _totalCard(BuildContext context, double total) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Amount due',
                  style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600)),
              Text('Total for selected period',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color:
                          scheme.onPrimaryContainer.withValues(alpha: 0.7))),
            ],
          ),
          Text(
            '₹${_money(total)}',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: scheme.onPrimaryContainer,
                ),
          ),
        ],
      ),
    );
  }

  Widget _includeToggle(BuildContext context, int count) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: SwitchListTile(
        value: _includeUnverified,
        onChanged: (v) => setState(() => _includeUnverified = v),
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        title: Text('Include unverified tiffins',
            style: TextStyle(
                color: scheme.onErrorContainer, fontWeight: FontWeight.w600)),
        subtitle: Text(
          _includeUnverified
              ? '$count auto-filled tiffin(s) are counted in the total.'
              : '$count auto-filled tiffin(s) are excluded from the total.',
          style: TextStyle(
              color: scheme.onErrorContainer.withValues(alpha: 0.8),
              fontSize: 12),
        ),
      ),
    );
  }

  Widget _mealFilterChips(BuildContext context, List<MealType> meals) {
    return Wrap(
      spacing: 8,
      children: [
        _filterChip(context, 'All days', null, _mealFilter == null,
            () => setState(() => _mealFilter = null)),
        for (final meal in meals)
          _filterChip(context, meal.label, meal.icon, _mealFilter == meal,
              () => setState(() => _mealFilter = meal)),
      ],
    );
  }

  Widget _filterChip(BuildContext context, String label, IconData? icon,
      bool selected, VoidCallback onTap) {
    return ChoiceChip(
      avatar: icon == null
          ? null
          : Icon(icon,
              size: 16,
              color: selected
                  ? Theme.of(context).colorScheme.onSecondaryContainer
                  : Theme.of(context).colorScheme.onSurfaceVariant),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _zeroState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          Icon(Icons.receipt_long_outlined, size: 56, color: scheme.outline),
          const SizedBox(height: 16),
          Text('Nothing to bill',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('No deliveries in this period.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: scheme.outline)),
        ],
      ),
    );
  }

  List<Widget> _dayTiles(
      BuildContext context, Person person, DateTimeRange range) {
    // Honour the meal filter chosen from the breakdown.
    final meals = MealType.values
        .where((t) => person.meals.any((m) => m.type == t))
        .where((t) => _mealFilter == null || t == _mealFilter)
        .toList();
    final start = DateTime(range.start.year, range.start.month, range.start.day);
    final end = DateTime(range.end.year, range.end.month, range.end.day);

    final tiles = <Widget>[];
    // Most recent day first.
    for (var day = end; !day.isBefore(start); day = day.subtract(const Duration(days: 1))) {
      tiles.add(_dayTile(context, person, meals, day));
      tiles.add(const SizedBox(height: 8));
    }
    return tiles;
  }

  Widget _dayTile(BuildContext context, Person person, List<MealType> meals,
      DateTime day) {
    final store = TiffinStore.instance;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DayDetailScreen(personId: person.id, day: day),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Column(
                  children: [
                    Text(_weekdayAbbr[day.weekday - 1],
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.outline)),
                    Text('${day.day}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final meal in meals)
                      _statusChip(
                          context, meal, store.recordFor(person.id, day, meal)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(BuildContext context, MealType meal, MealRecord? r) {
    final scheme = Theme.of(context).colorScheme;
    Color bg;
    Color fg;
    IconData icon;
    String label;

    if (r == null || r.quantity == 0) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.outline;
      icon = Icons.close_rounded;
      label = meal.label;
    } else if (r.auto) {
      bg = scheme.errorContainer;
      fg = scheme.onErrorContainer;
      icon = Icons.priority_high_rounded;
      label = meal.label;
    } else {
      bg = scheme.primaryContainer;
      fg = scheme.onPrimaryContainer;
      icon = Icons.check_rounded;
      label = r.quantity > 1 ? '${meal.label} ×${r.quantity}' : meal.label;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(meal.icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(width: 2),
          Icon(icon, size: 13, color: fg),
        ],
      ),
    );
  }

  /// Build an invoice PDF for the current range and open the OS share sheet
  /// (WhatsApp, email, etc.) so the vendor can send it to the customer.
  Future<void> _sharePdf(
      Person person, DateTimeRange range, BillResult result) async {
    final store = TiffinStore.instance;
    final meals = MealType.values
        .where((t) => person.meals.any((m) => m.type == t))
        .toList();
    final start = DateTime(range.start.year, range.start.month, range.start.day);
    final end = DateTime(range.end.year, range.end.month, range.end.day);

    final days = <BillDay>[];
    for (var day = start;
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))) {
      days.add(BillDay(day, {
        for (final m in meals) m: store.recordFor(person.id, day, m),
      }));
    }

    try {
      final bytes = await buildBillPdf(
        brand: 'Tiffin Khaata',
        personName: person.name,
        start: start,
        end: end,
        meals: meals,
        result: result,
        includeUnverified: _includeUnverified,
        days: days,
        generatedAt: DateTime.now(),
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'TiffinKhaata_${_slug(person.name)}_'
            '${_fileDate(start)}-${_fileDate(end)}.pdf',
      );
    } catch (e) {
      _toast('Could not generate the PDF. Please try again.');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static String _slug(String name) {
    final s = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final trimmed = s.replaceAll(RegExp(r'^-+|-+$'), '');
    return trimmed.isEmpty ? 'customer' : trimmed;
  }

  static String _fileDate(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _range,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year, now.month, now.day), // no future billing
    );
    if (picked != null) setState(() => _range = picked);
  }

  static String _fmt(DateTime d) => '${d.day} ${_monthAbbr[d.month - 1]}';

  static String _money(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}
