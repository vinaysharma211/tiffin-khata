import 'package:flutter/material.dart';

import 'models/person.dart';

/// Consistent Material icons for each meal — they align far better than the
/// mixed emojis they replaced.
extension MealTypeIcon on MealType {
  IconData get icon {
    switch (this) {
      case MealType.breakfast:
        return Icons.wb_twilight; // sunrise
      case MealType.lunch:
        return Icons.wb_sunny; // midday sun
      case MealType.dinner:
        return Icons.bedtime; // moon
    }
  }
}
