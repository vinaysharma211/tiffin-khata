import 'person.dart';

/// Vendor-configurable cutoff times. After a meal's cutoff passes on a given
/// day, any meal the vendor never toggled is auto-marked as delivered (red).
///
/// Times are stored as minutes from midnight so they survive JSON round-trips
/// without depending on Flutter's [TimeOfDay].
class VendorSettings {
  final int breakfastCutoffMin;
  final int lunchCutoffMin;
  final int dinnerCutoffMin;

  /// Whether to send a local reminder before each meal's cutoff.
  final bool remindersEnabled;

  /// How many minutes before a cutoff the reminder fires.
  final int reminderLeadMin;

  const VendorSettings({
    this.breakfastCutoffMin = 11 * 60, // 11:00
    this.lunchCutoffMin = 15 * 60, // 15:00
    this.dinnerCutoffMin = 22 * 60, // 22:00
    this.remindersEnabled = false,
    this.reminderLeadMin = 15,
  });

  /// Cutoff for [meal] expressed as minutes from midnight.
  int cutoffMinFor(MealType meal) {
    switch (meal) {
      case MealType.breakfast:
        return breakfastCutoffMin;
      case MealType.lunch:
        return lunchCutoffMin;
      case MealType.dinner:
        return dinnerCutoffMin;
    }
  }

  VendorSettings copyWith({
    int? breakfastCutoffMin,
    int? lunchCutoffMin,
    int? dinnerCutoffMin,
    bool? remindersEnabled,
    int? reminderLeadMin,
  }) {
    return VendorSettings(
      breakfastCutoffMin: breakfastCutoffMin ?? this.breakfastCutoffMin,
      lunchCutoffMin: lunchCutoffMin ?? this.lunchCutoffMin,
      dinnerCutoffMin: dinnerCutoffMin ?? this.dinnerCutoffMin,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      reminderLeadMin: reminderLeadMin ?? this.reminderLeadMin,
    );
  }

  Map<String, dynamic> toJson() => {
        'breakfastCutoffMin': breakfastCutoffMin,
        'lunchCutoffMin': lunchCutoffMin,
        'dinnerCutoffMin': dinnerCutoffMin,
        'remindersEnabled': remindersEnabled,
        'reminderLeadMin': reminderLeadMin,
      };

  factory VendorSettings.fromJson(Map<String, dynamic> json) => VendorSettings(
        breakfastCutoffMin: json['breakfastCutoffMin'] as int? ?? 11 * 60,
        lunchCutoffMin: json['lunchCutoffMin'] as int? ?? 15 * 60,
        dinnerCutoffMin: json['dinnerCutoffMin'] as int? ?? 22 * 60,
        remindersEnabled: json['remindersEnabled'] as bool? ?? false,
        reminderLeadMin: json['reminderLeadMin'] as int? ?? 15,
      );
}
