import 'package:flutter/material.dart';

import '../models/meal_record.dart';
import '../models/person.dart';
import '../store/tiffin_store.dart';
import '../widgets/meal_quantity_row.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December'
];
const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
];

/// Full-page detail for a single day: set each meal's delivery, add a note,
/// and review that day's activity log.
class DayDetailScreen extends StatefulWidget {
  final String personId;
  final DateTime day;
  const DayDetailScreen({
    super.key,
    required this.personId,
    required this.day,
  });

  @override
  State<DayDetailScreen> createState() => _DayDetailScreenState();
}

class _DayDetailScreenState extends State<DayDetailScreen> {
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(
      text: TiffinStore.instance.noteFor(widget.personId, widget.day),
    );
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = TiffinStore.instance;
    final scheme = Theme.of(context).colorScheme;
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
        final log = store.activityFor(widget.personId, onDay: widget.day);

        double priceOf(MealType meal) {
          for (final m in person.meals) {
            if (m.type == meal) return m.price;
          }
          return 0;
        }

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_fmtDay(widget.day)),
                Text(
                  '${_weekday(widget.day)} · ${person.name}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.outline, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _label(context, 'MEALS'),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (final meal in meals)
                      MealDeliveryRow(
                        personId: widget.personId,
                        day: widget.day,
                        meal: meal,
                        price: priceOf(meal),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _label(context, 'NOTE'),
              const SizedBox(height: 8),
              TextField(
                controller: _noteController,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'e.g. extra spicy, deliver to office',
                  prefixIcon: Icon(Icons.sticky_note_2_outlined),
                ),
                onChanged: (v) =>
                    store.setNote(widget.personId, widget.day, v),
              ),
              const SizedBox(height: 20),
              _label(context, 'ACTIVITY'),
              const SizedBox(height: 8),
              if (log.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('No changes yet.',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: scheme.outline)),
                )
              else
                for (final r in log) _logRow(context, r),
            ],
          ),
        );
      },
    );
  }

  Widget _label(BuildContext context, String text) => Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.outline, letterSpacing: 1),
      );

  Widget _logRow(BuildContext context, MealRecord r) {
    final manual = !r.auto;
    final color = manual ? Colors.green.shade600 : Colors.orange.shade700;
    final time = _fmtTime(r.updatedAt);
    final what = r.quantity == 0
        ? 'not delivered'
        : (r.quantity == 1 ? 'delivered' : 'delivered ×${r.quantity}');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child:
                Icon(manual ? Icons.person : Icons.bolt, size: 16, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r.meal.label} — $what',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(manual ? 'Set by you' : 'Auto-filled',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Text(time, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  static String _weekday(DateTime d) => _weekdays[d.weekday - 1];

  static String _fmtDay(DateTime d) =>
      '${d.day} ${_monthNames[d.month - 1]} ${d.year}';

  static String _fmtTime(DateTime t) {
    final period = t.hour >= 12 ? 'PM' : 'AM';
    var h = t.hour % 12;
    if (h == 0) h = 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m $period';
  }
}
