import 'person.dart';

/// One named tiffin within a meal — used only when a customer orders more than
/// one (e.g. an extra for a guest). The common case has no [TiffinOrder]s at
/// all; the meal is just delivered (quantity 1) or not (0).
class TiffinOrder {
  final String name;
  final int count;
  const TiffinOrder({required this.name, required this.count});

  Map<String, dynamic> toJson() => {'name': name, 'count': count};

  factory TiffinOrder.fromJson(Map<String, dynamic> json) => TiffinOrder(
        name: json['name'] as String? ?? '',
        count: json['count'] as int? ?? 1,
      );
}

/// A single day's delivery decision for one meal of one person.
///
/// The absence of a [MealRecord] for a `(person, date, meal)` means
/// "not yet decided". [quantity] is the number of orders for that meal that
/// day (0 = not delivered). When the vendor sets it we store [auto] = false;
/// when the cutoff passes untouched the system fills [quantity] = 1 with
/// [auto] = true (flagged red until the vendor verifies it).
class MealRecord {
  final String personId;

  /// Date-only key in `yyyy-mm-dd` (local time).
  final String date;
  final MealType meal;

  /// Total tiffins of this meal on this day. 0 = not delivered. For a simple
  /// toggle this is 1; with [orders] it is the sum of their counts.
  final int quantity;

  /// EXTRA named tiffins for other people, on top of the main person's tiffin.
  /// Empty for the common single-tiffin case. Total [quantity] = 1 (main) +
  /// sum of these counts.
  final List<TiffinOrder> orders;

  /// True when the system filled this in because the cutoff passed and the
  /// vendor never set it. Shown in red until the vendor verifies it.
  final bool auto;

  /// When this record was last written — drives the activity log.
  final DateTime updatedAt;

  const MealRecord({
    required this.personId,
    required this.date,
    required this.meal,
    required this.quantity,
    this.orders = const [],
    required this.auto,
    required this.updatedAt,
  });

  /// Whether this meal counts toward the bill at all.
  bool get delivered => quantity > 0;

  /// Stable key for the current-state map.
  String get key => makeKey(personId, date, meal);

  static String makeKey(String personId, String date, MealType meal) =>
      '$personId|$date|${meal.name}';

  MealRecord copyWith({
    int? quantity,
    List<TiffinOrder>? orders,
    bool? auto,
    DateTime? updatedAt,
  }) {
    return MealRecord(
      personId: personId,
      date: date,
      meal: meal,
      quantity: quantity ?? this.quantity,
      orders: orders ?? this.orders,
      auto: auto ?? this.auto,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'personId': personId,
        'date': date,
        'meal': meal.name,
        'quantity': quantity,
        'orders': orders.map((o) => o.toJson()).toList(),
        'auto': auto,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory MealRecord.fromJson(Map<String, dynamic> json) => MealRecord(
        personId: json['personId'] as String,
        date: json['date'] as String,
        meal: MealType.values.firstWhere(
          (t) => t.name == json['meal'],
          orElse: () => MealType.breakfast,
        ),
        // Back-compat: older records stored a `delivered` bool.
        quantity: json['quantity'] as int? ??
            ((json['delivered'] as bool? ?? false) ? 1 : 0),
        orders: (json['orders'] as List<dynamic>? ?? [])
            .map((o) => TiffinOrder.fromJson(o as Map<String, dynamic>))
            .toList(),
        auto: json['auto'] as bool? ?? false,
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}
