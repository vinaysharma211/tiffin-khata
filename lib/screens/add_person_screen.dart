import 'package:flutter/material.dart';

import '../meal_icons.dart';
import '../models/person.dart';
import '../store/tiffin_store.dart';

/// Editable state for one meal option in the form.
class _MealDraft {
  bool enabled;
  final TextEditingController items;
  final TextEditingController price;

  _MealDraft({required this.enabled, String items = '', String price = ''})
      : items = TextEditingController(text: items),
        price = TextEditingController(text: price);

  void dispose() {
    items.dispose();
    price.dispose();
  }
}

/// Screen to add a new person or edit an existing one.
class AddPersonScreen extends StatefulWidget {
  final Person? existing;
  const AddPersonScreen({super.key, this.existing});

  @override
  State<AddPersonScreen> createState() => _AddPersonScreenState();
}

class _AddPersonScreenState extends State<AddPersonScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final Map<MealType, _MealDraft> _drafts;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '')
      ..addListener(_refresh);

    _drafts = {
      for (final type in MealType.values) type: _MealDraft(enabled: false),
    };

    if (existing != null) {
      for (final meal in existing.meals) {
        _drafts[meal.type] = _MealDraft(
          enabled: true,
          items: meal.items,
          price: meal.price == 0 ? '' : _trimPrice(meal.price),
        );
      }
    }
    for (final d in _drafts.values) {
      d.price.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  String _trimPrice(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  double get _perDayTotal {
    double t = 0;
    for (final d in _drafts.values) {
      if (d.enabled) t += double.tryParse(d.price.text.trim()) ?? 0;
    }
    return t;
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final d in _drafts.values) {
      d.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final meals = <Meal>[];
    for (final entry in _drafts.entries) {
      if (!entry.value.enabled) continue;
      final price = double.tryParse(entry.value.price.text.trim()) ?? 0;
      meals.add(Meal(
        type: entry.key,
        items: entry.value.items.text.trim(),
        price: price,
      ));
    }

    if (meals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one meal.')),
      );
      return;
    }

    final store = TiffinStore.instance;
    if (_isEditing) {
      store.updatePerson(
        widget.existing!.copyWith(name: _nameController.text.trim(), meals: meals),
      );
    } else {
      store.addPerson(Person(
        id: store.newId(),
        name: _nameController.text.trim(),
        meals: meals,
      ));
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit person' : 'Add person')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _avatarPreview(context, scheme),
            const SizedBox(height: 20),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Rahul Sharma',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 24),
            Text(
              'MEALS',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.outline,
                    letterSpacing: 1,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Pick the meals this person gets and set each price.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.outline),
            ),
            const SizedBox(height: 12),
            for (final type in MealType.values) ...[
              _mealCard(type),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _saveBar(context, scheme),
    );
  }

  Widget _avatarPreview(BuildContext context, ColorScheme scheme) {
    final name = _nameController.text.trim();
    final initials = _initials(name);
    return Center(
      child: Column(
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: scheme.primaryContainer,
            child: Text(
              initials,
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.bold,
                fontSize: 26,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            name.isEmpty ? 'New person' : name,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _mealCard(MealType type) {
    final scheme = Theme.of(context).colorScheme;
    final draft = _drafts[type]!;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            value: draft.enabled,
            onChanged: (v) => setState(() => draft.enabled = v),
            secondary: CircleAvatar(
              backgroundColor: draft.enabled
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              child: Icon(
                type.icon,
                size: 20,
                color: draft.enabled
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
            title: Text(type.label,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(draft.enabled ? 'Included' : 'Not included'),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState: draft.enabled
                ? CrossFadeState.showFirst
                : CrossFadeState.showSecond,
            firstChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: [
                  TextFormField(
                    controller: draft.items,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'What to add (optional)',
                      hintText: 'e.g. 2 roti, sabzi, rice',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: draft.price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Price',
                      prefixText: '₹ ',
                    ),
                    validator: (v) {
                      if (!draft.enabled) return null;
                      final text = v?.trim() ?? '';
                      if (text.isEmpty) return null;
                      if (double.tryParse(text) == null) return 'Invalid price';
                      return null;
                    },
                  ),
                ],
              ),
            ),
            secondChild: const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _saveBar(BuildContext context, ColorScheme scheme) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Per day',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.outline)),
                Text(
                  '₹${_money(_perDayTotal)}',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: Text(_isEditing ? 'Save changes' : 'Add person'),
              ),
            ),
          ],
        ),
      ),
    );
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
