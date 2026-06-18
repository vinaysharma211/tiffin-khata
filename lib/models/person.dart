import 'dart:convert';

/// The three meals a person can subscribe to.
enum MealType { breakfast, lunch, dinner }

extension MealTypeLabel on MealType {
  String get label {
    switch (this) {
      case MealType.breakfast:
        return 'Breakfast';
      case MealType.lunch:
        return 'Lunch';
      case MealType.dinner:
        return 'Dinner';
    }
  }
}

/// A single meal entry for a person — what they want to eat and its price.
class Meal {
  final MealType type;

  /// What the user wants to add for this meal (items / notes).
  final String items;

  /// Price for this meal.
  final double price;

  const Meal({
    required this.type,
    required this.items,
    required this.price,
  });

  Meal copyWith({MealType? type, String? items, double? price}) {
    return Meal(
      type: type ?? this.type,
      items: items ?? this.items,
      price: price ?? this.price,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'items': items,
        'price': price,
      };

  factory Meal.fromJson(Map<String, dynamic> json) => Meal(
        type: MealType.values.firstWhere(
          (t) => t.name == json['type'],
          orElse: () => MealType.breakfast,
        ),
        items: json['items'] as String? ?? '',
        price: (json['price'] as num?)?.toDouble() ?? 0,
      );
}

/// A person being tracked, with the meals they have signed up for.
class Person {
  final String id;
  final String name;
  final List<Meal> meals;

  const Person({
    required this.id,
    required this.name,
    required this.meals,
  });

  /// Total price across all meals for this person.
  double get total => meals.fold(0, (sum, m) => sum + m.price);

  Person copyWith({String? id, String? name, List<Meal>? meals}) {
    return Person(
      id: id ?? this.id,
      name: name ?? this.name,
      meals: meals ?? this.meals,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'meals': meals.map((m) => m.toJson()).toList(),
      };

  factory Person.fromJson(Map<String, dynamic> json) => Person(
        id: json['id'] as String,
        name: json['name'] as String,
        meals: (json['meals'] as List<dynamic>? ?? [])
            .map((m) => Meal.fromJson(m as Map<String, dynamic>))
            .toList(),
      );

  static String encodeList(List<Person> people) =>
      jsonEncode(people.map((p) => p.toJson()).toList());

  static List<Person> decodeList(String source) {
    final data = jsonDecode(source) as List<dynamic>;
    return data
        .map((p) => Person.fromJson(p as Map<String, dynamic>))
        .toList();
  }
}
