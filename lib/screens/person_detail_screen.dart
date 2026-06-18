import 'package:flutter/material.dart';

import '../models/person.dart';
import '../store/tiffin_store.dart';
import '../widgets/meal_quantity_row.dart';
import 'add_person_screen.dart';
import 'bill_screen.dart';
import 'daily_tracker_screen.dart';

/// Shows all the information for a single person.
class PersonDetailScreen extends StatelessWidget {
  final String personId;
  const PersonDetailScreen({super.key, required this.personId});

  @override
  Widget build(BuildContext context) {
    final store = TiffinStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final person = store.byId(personId);
        if (person == null) {
          // Person was deleted — bail back to home.
          return const Scaffold(
            body: Center(child: Text('Person not found')),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(person.name),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddPersonScreen(existing: person),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Delete',
                onPressed: () => _confirmDelete(context, person),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _header(context, person),
              const SizedBox(height: 16),
              _actions(context, person),
              const SizedBox(height: 24),
              _sectionLabel(context, 'TODAY'),
              const SizedBox(height: 8),
              _todayCard(context, store, person),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.outline,
            letterSpacing: 1,
          ),
    );
  }

  Widget _header(BuildContext context, Person person) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: scheme.primaryContainer,
                  child: Text(
                    _initials(person.name),
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${person.meals.length} meal${person.meals.length == 1 ? '' : 's'} subscribed',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.outline),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AddPersonScreen(existing: person),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Text('Price per day',
                        style: Theme.of(context).textTheme.bodyMedium),
                    const Spacer(),
                    Text(
                      '₹${_money(person.total)}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.edit_outlined, size: 16, color: scheme.outline),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, Person person) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('Daily tracker'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DailyTrackerScreen(personId: person.id),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Generate bill'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => BillScreen(personId: person.id),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _todayCard(BuildContext context, TiffinStore store, Person person) {
    final today = DateTime.now();
    final meals = MealType.values
        .where((t) => person.meals.any((m) => m.type == t))
        .toList();
    double priceOf(MealType meal) {
      for (final m in person.meals) {
        if (m.type == meal) return m.price;
      }
      return 0;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text("Today's delivery",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (final meal in meals)
              MealDeliveryRow(
                personId: person.id,
                day: today,
                meal: meal,
                price: priceOf(meal),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Person person) async {
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete person?'),
        content: Text('Remove ${person.name} and their meals?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await TiffinStore.instance.removePerson(person.id);
      navigator.pop();
    }
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  static String _money(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}
