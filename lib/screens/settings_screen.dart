import 'package:flutter/material.dart';

import '../meal_icons.dart';
import '../models/person.dart';
import '../models/vendor_settings.dart';
import '../services/notification_service.dart';
import '../store/tiffin_store.dart';

/// Lets the vendor configure the per-meal cutoff times used by auto-mark.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = TiffinStore.instance;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final s = store.settings;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text('APPEARANCE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.outline, letterSpacing: 1)),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('System'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Light'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Dark'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {store.themeMode},
                onSelectionChanged: (s) => store.setThemeMode(s.first),
                showSelectedIcon: false,
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: scheme.onSecondaryContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'If a meal is never toggled before its cutoff, it is '
                        'auto-marked as delivered (in red) so you can verify it later.',
                        style: TextStyle(
                            color: scheme.onSecondaryContainer, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('AUTO-MARK CUTOFFS',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.outline, letterSpacing: 1)),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < MealType.values.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 16),
                      _cutoffTile(context, store, s, MealType.values[i]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('REMINDERS',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.outline, letterSpacing: 1)),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        child: Icon(Icons.notifications_active_outlined,
                            size: 20, color: scheme.onPrimaryContainer),
                      ),
                      title: const Text('Pre-cutoff reminder',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text(
                          'Get notified before each cutoff so you can set or '
                          'verify tiffins in time.'),
                      value: s.remindersEnabled,
                      onChanged: (on) =>
                          _toggleReminders(context, store, s, on),
                    ),
                    if (s.remindersEnabled) ...[
                      const Divider(height: 1, indent: 16),
                      _leadTimeTile(context, store, s),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleReminders(
    BuildContext context,
    TiffinStore store,
    VendorSettings s,
    bool on,
  ) async {
    if (on) {
      final granted = await NotificationService.instance.requestPermissions();
      if (!granted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Notifications are blocked. Enable them in system settings to '
                'get reminders.'),
          ),
        );
      }
    }
    await store.updateSettings(s.copyWith(remindersEnabled: on));
  }

  Widget _leadTimeTile(
    BuildContext context,
    TiffinStore store,
    VendorSettings s,
  ) {
    const choices = [5, 10, 15, 30, 60];
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: const SizedBox(width: 40),
      title: const Text('Remind me before cutoff',
          style: TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${s.reminderLeadMin} min before'),
      trailing: Icon(Icons.chevron_right, size: 20, color: scheme.outline),
      onTap: () async {
        final picked = await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Remind me before cutoff'),
            children: [
              for (final m in choices)
                ListTile(
                  title: Text('$m minutes before'),
                  trailing: m == s.reminderLeadMin
                      ? Icon(Icons.check, color: scheme.primary)
                      : null,
                  onTap: () => Navigator.of(context).pop(m),
                ),
            ],
          ),
        );
        if (picked == null) return;
        await store.updateSettings(s.copyWith(reminderLeadMin: picked));
      },
    );
  }

  Widget _cutoffTile(
    BuildContext context,
    TiffinStore store,
    VendorSettings s,
    MealType meal,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final minutes = s.cutoffMinFor(meal);
    final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: scheme.primaryContainer,
        child: Icon(meal.icon, size: 20, color: scheme.onPrimaryContainer),
      ),
      title: Text(meal.label,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: const Text('Cutoff time'),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          time.format(context),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: time,
        );
        if (picked == null) return;
        final mins = picked.hour * 60 + picked.minute;
        final updated = switch (meal) {
          MealType.breakfast => s.copyWith(breakfastCutoffMin: mins),
          MealType.lunch => s.copyWith(lunchCutoffMin: mins),
          MealType.dinner => s.copyWith(dinnerCutoffMin: mins),
        };
        await store.updateSettings(updated);
      },
    );
  }
}
