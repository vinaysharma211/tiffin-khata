import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/person.dart';

/// One scheduled pre-cutoff reminder for a single person's meal on a day.
class MealReminder {
  final String personId;
  final String personName;
  final MealType meal;

  /// What this person ordered for the meal (may be empty).
  final String items;

  /// The meal's price for this person.
  final double price;

  /// When the notification should fire (local wall-clock).
  final DateTime fireAt;

  /// The meal's cutoff time that day, for the message body.
  final DateTime cutoffAt;

  const MealReminder({
    required this.personId,
    required this.personName,
    required this.meal,
    required this.items,
    required this.price,
    required this.fireAt,
    required this.cutoffAt,
  });
}

/// Wraps `flutter_local_notifications` for the pre-cutoff reminders.
///
/// Only does anything on Android/iOS — on desktop/web the methods are no-ops
/// so the rest of the app (and tests) can call them unconditionally.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _channelId = 'cutoff_reminders';
  static const _channelName = 'Cutoff reminders';
  static const _channelDesc =
      'Reminds you to set tiffins before each meal cutoff.';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init() async {
    if (!_supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Fall back to UTC if the platform can't report a zone.
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      // We request permissions explicitly when the user enables reminders.
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
    );
    _ready = true;
  }

  /// Ask the OS for permission to post notifications. Returns whether granted.
  Future<bool> requestPermissions() async {
    if (!_supported) return false;
    await init();
    if (Platform.isIOS) {
      final granted = await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      return granted ?? false;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission();
    return granted ?? false;
  }

  Future<void> cancelAll() async {
    if (!_supported) return;
    await init();
    await _plugin.cancelAll();
  }

  /// Replace all scheduled reminders with [reminders]. Each is a per-person
  /// notification ("Rohan's lunch is pending"), grouped per meal under a
  /// summary so a long customer list collapses neatly instead of flooding the
  /// tray. Always cancels everything first, so this both reschedules and prunes.
  Future<void> schedule(List<MealReminder> reminders) async {
    if (!_supported) return;
    await init();
    await _plugin.cancelAll();
    if (reminders.isEmpty) return;

    // Group by meal so each meal gets one collapsible bundle.
    final byMeal = <MealType, List<MealReminder>>{};
    for (final r in reminders) {
      byMeal.putIfAbsent(r.meal, () => []).add(r);
    }

    // Ids: summaries take the small meal-index slots; people take 10+.
    var id = 10;
    for (final entry in byMeal.entries) {
      final meal = entry.key;
      final list = entry.value;
      final groupKey = 'cutoff_${meal.name}';

      for (final r in list) {
        await _plugin.zonedSchedule(
          id: id++,
          title: '${r.personName}\'s ${meal.label.toLowerCase()} is pending',
          body: _personBody(r),
          scheduledDate: tz.TZDateTime.from(r.fireAt, tz.local),
          notificationDetails: _personDetails(groupKey),
          // Inexact is fine for a heads-up and avoids the exact-alarm permission.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }

      // A group summary only helps once there's more than one in the bundle.
      if (list.length > 1) {
        await _plugin.zonedSchedule(
          id: meal.index,
          title: '${meal.label} cutoff approaching',
          body: '${list.length} tiffins to set before ${_fmt(list.first.cutoffAt)}',
          scheduledDate: tz.TZDateTime.from(list.first.fireAt, tz.local),
          notificationDetails: _summaryDetails(groupKey, list),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    }
  }

  String _personBody(MealReminder r) {
    final detail = [
      if (r.items.trim().isNotEmpty) r.items.trim(),
      if (r.price > 0) '₹${_money(r.price)}',
    ].join('  •  ');
    final time = _fmt(r.cutoffAt);
    return detail.isEmpty
        ? 'Set before the $time cutoff — tap to verify.'
        : '$detail — set before the $time cutoff. Tap to verify.';
  }

  NotificationDetails _personDetails(String groupKey) => NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          groupKey: groupKey,
        ),
        iOS: DarwinNotificationDetails(threadIdentifier: groupKey),
      );

  NotificationDetails _summaryDetails(
    String groupKey,
    List<MealReminder> list,
  ) {
    final lines = [
      for (final r in list)
        r.items.trim().isEmpty
            ? r.personName
            : '${r.personName} — ${r.items.trim()}',
    ];
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        groupKey: groupKey,
        setAsGroupSummary: true,
        styleInformation: InboxStyleInformation(lines),
      ),
      iOS: DarwinNotificationDetails(threadIdentifier: groupKey),
    );
  }

  /// Drop a trailing `.0` so prices read `60` not `60.0`.
  static String _money(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  /// 12-hour clock like `3:00 PM`, independent of any BuildContext.
  static String _fmt(DateTime t) {
    final h24 = t.hour;
    final period = h24 < 12 ? 'AM' : 'PM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h12:$m $period';
  }
}
