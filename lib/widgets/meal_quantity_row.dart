import 'package:flutter/material.dart';

import '../meal_icons.dart';
import '../models/meal_record.dart';
import '../models/person.dart';
import '../store/tiffin_store.dart';

/// One meal row: a simple delivered on/off toggle, plus a "multiple tiffins"
/// sub-option to itemise named orders for the rare multi-order case.
/// Auto-filled (red) meals get a green ✓ confirm. Disabled for future days.
class MealDeliveryRow extends StatelessWidget {
  final String personId;
  final DateTime day;
  final MealType meal;
  final double price;

  const MealDeliveryRow({
    super.key,
    required this.personId,
    required this.day,
    required this.meal,
    required this.price,
  });

  @override
  Widget build(BuildContext context) {
    final store = TiffinStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final editable = !TiffinStore.isFuture(day);
    final r = store.recordFor(personId, day, meal);
    final qty = r?.quantity ?? 0;
    final orders = r?.orders ?? const <TiffinOrder>[];
    final delivered = qty > 0;
    final unverified = r != null && r.auto && qty > 0;

    final String subtitle;
    if (!editable) {
      subtitle = 'Upcoming — not yet';
    } else if (unverified) {
      subtitle = 'Auto-filled — confirm or adjust';
    } else if (!delivered) {
      subtitle = '₹${_money(price)} each';
    } else if (orders.isEmpty) {
      subtitle = 'Delivered · ₹${_money(price)}';
    } else {
      final extras = orders
          .map((o) => '${o.name.isEmpty ? 'Extra' : o.name}×${o.count}')
          .join(' + ');
      subtitle = '$qty tiffins · ₹${_money(price * qty)}\n1 main + $extras';
    }

    return ListTile(
      isThreeLine: orders.isNotEmpty,
      leading: Icon(meal.icon, size: 24, color: scheme.onSurfaceVariant),
      title: Text(
        meal.label,
        style: unverified ? TextStyle(color: scheme.error) : null,
      ),
      subtitle: Text(
        subtitle,
        style: unverified ? TextStyle(color: scheme.error) : null,
      ),
      trailing: !editable
          ? Text('—', style: TextStyle(color: scheme.outline))
          : unverified
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 34,
                      child: FilledButton.icon(
                        onPressed: () => store.confirm(personId, day, meal),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Verify'),
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      iconSize: 20,
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Mark not delivered',
                      color: scheme.outline,
                      onPressed: () => store.setMealDelivered(
                          personId, day, meal,
                          delivered: false),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (delivered)
                      IconButton(
                        icon: const Icon(Icons.group_add_outlined),
                        tooltip: 'Extra tiffins for others',
                        onPressed: () => _editExtras(context, store, orders),
                      ),
                    Switch(
                      value: delivered,
                      onChanged: (v) => store.setMealDelivered(
                          personId, day, meal,
                          delivered: v),
                    ),
                  ],
                ),
    );
  }

  Future<void> _editExtras(
    BuildContext context,
    TiffinStore store,
    List<TiffinOrder> existing,
  ) async {
    final result = await showModalBottomSheet<List<TiffinOrder>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExtrasEditor(meal: meal, existing: existing),
    );
    if (result != null) {
      await store.setMealExtras(personId, day, meal, result);
    }
  }

  static String _money(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

/// Bottom sheet to add/remove EXTRA tiffins for other people. The main
/// person's tiffin is fixed at 1 (from the toggle); extras add on top.
class _ExtrasEditor extends StatefulWidget {
  final MealType meal;
  final List<TiffinOrder> existing;
  const _ExtrasEditor({required this.meal, required this.existing});

  @override
  State<_ExtrasEditor> createState() => _ExtrasEditorState();
}

class _OrderDraft {
  final TextEditingController name;
  int count;
  _OrderDraft({String name = '', this.count = 1})
      : name = TextEditingController(text: name);
  void dispose() => name.dispose();
}

class _ExtrasEditorState extends State<_ExtrasEditor> {
  late final List<_OrderDraft> _drafts;

  @override
  void initState() {
    super.initState();
    _drafts = widget.existing.isEmpty
        ? [_OrderDraft()]
        : widget.existing
            .map((o) => _OrderDraft(name: o.name, count: o.count))
            .toList();
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  void _save() {
    final extras = _drafts
        .where((d) => d.count > 0)
        .map((d) => TiffinOrder(name: d.name.text.trim(), count: d.count))
        .toList();
    Navigator.of(context).pop(extras);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extraTotal = _drafts.fold<int>(0, (s, d) => s + d.count);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(widget.meal.icon, size: 24, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Text('Extra ${widget.meal.label} tiffins',
                  style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
          const SizedBox(height: 4),
          Text('Other people who also got this meal. The main tiffin is '
              'already counted.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          // Fixed main tiffin line.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.person, size: 18, color: scheme.outline),
                const SizedBox(width: 10),
                const Expanded(
                    child: Text('Main tiffin',
                        style: TextStyle(fontWeight: FontWeight.w600))),
                const Text('×1'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _drafts.length; i++) _draftRow(i),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => setState(() => _drafts.add(_OrderDraft())),
            icon: const Icon(Icons.add),
            label: const Text('Add person'),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${1 + extraTotal} tiffins total',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold)),
              FilledButton(onPressed: _save, child: const Text('Save')),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _draftRow(int i) {
    final d = _drafts[i];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: d.name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Guest, Office',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.remove),
            onPressed: d.count > 1 ? () => setState(() => d.count--) : null,
          ),
          SizedBox(
            width: 20,
            child: Text('${d.count}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => setState(() => d.count++),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Remove',
            onPressed: () => setState(() => _drafts.removeAt(i).dispose()),
          ),
        ],
      ),
    );
  }
}
