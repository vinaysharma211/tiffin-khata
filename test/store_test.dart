import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiffin_khaata/models/meal_record.dart';
import 'package:tiffin_khaata/models/person.dart';
import 'package:tiffin_khaata/store/tiffin_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final store = TiffinStore.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    // Clean slate: drop any people carried over from a previous test.
    for (final p in store.people.toList()) {
      await store.removePerson(p.id);
    }
  });

  Future<Person> addLunchDinnerPerson() async {
    final p = Person(
      id: store.newId(),
      name: 'Asha',
      meals: const [
        Meal(type: MealType.lunch, items: 'Dal rice', price: 60),
        Meal(type: MealType.dinner, items: 'Roti sabzi', price: 80),
      ],
    );
    await store.addPerson(p);
    return p;
  }

  test('past days auto-mark all subscribed meals as delivered (red) and bill', () async {
    final p = await addLunchDinnerPerson();
    final now = DateTime.now();
    final start = now.subtract(const Duration(days: 3));
    final end = now.subtract(const Duration(days: 1));

    final bill = store.bill(p.id, start, end);

    // 3 days × (lunch 60 + dinner 80) = 420, all auto-filled.
    expect(bill.lines[MealType.lunch]!.count, 3);
    expect(bill.lines[MealType.dinner]!.count, 3);
    expect(bill.total, 420);
    expect(bill.autoUnverifiedCount, 6);
  });

  test('manual skip excludes a meal from the bill and clears auto flag', () async {
    final p = await addLunchDinnerPerson();
    final now = DateTime.now();
    final day = now.subtract(const Duration(days: 1));

    // Vendor says lunch was NOT delivered yesterday.
    await store.setMealDelivered(p.id, day, MealType.lunch, delivered: false);

    final bill = store.bill(p.id, day, day);
    expect(bill.lines[MealType.lunch]!.count, 0); // skipped, not billed
    expect(bill.lines[MealType.dinner]!.count, 1); // auto-filled delivered
    expect(bill.total, 80);

    // The lunch record is manual (no longer red) and logged.
    final lunch = store.recordFor(p.id, day, MealType.lunch);
    expect(lunch!.auto, false);
    expect(store.activityFor(p.id, onDay: day).isNotEmpty, true);
  });

  test('extra tiffins add on top of the main one (1 + extras)', () async {
    final p = await addLunchDinnerPerson();
    final now = DateTime.now();
    final day = now.subtract(const Duration(days: 1));

    // Main lunch (1) + two extra people = 3.
    await store.setMealExtras(p.id, day, MealType.lunch, const [
      TiffinOrder(name: 'Guest', count: 1),
      TiffinOrder(name: 'Office', count: 1),
    ]);

    final lunch = store.recordFor(p.id, day, MealType.lunch)!;
    expect(lunch.quantity, 3); // 1 main + 2 extras
    expect(lunch.orders.length, 2); // only the extras are stored

    final bill = store.bill(p.id, day, day);
    expect(bill.lines[MealType.lunch]!.count, 3);
    expect(bill.lines[MealType.lunch]!.subtotal, 180); // 3 × 60
    expect(bill.lines[MealType.dinner]!.count, 1); // auto-filled
    expect(bill.total, 260); // 180 + 80
  });

  test('per-meal autoCount and excluding unverified from the total', () async {
    final p = await addLunchDinnerPerson();
    final now = DateTime.now();
    final day = now.subtract(const Duration(days: 1));

    // Verify lunch manually; leave dinner auto-filled.
    await store.setMealDelivered(p.id, day, MealType.lunch, delivered: true);

    final bill = store.bill(p.id, day, day);
    final lunch = bill.lines[MealType.lunch]!;
    final dinner = bill.lines[MealType.dinner]!;

    expect(lunch.autoCount, 0); // manually verified
    expect(dinner.autoCount, 1); // still auto

    // Include unverified → lunch 60 + dinner 80 = 140.
    expect(lunch.subtotalFor(true) + dinner.subtotalFor(true), 140);
    // Exclude unverified → only verified lunch counts = 60.
    expect(lunch.subtotalFor(false) + dinner.subtotalFor(false), 60);
  });

  test('future days cannot be set', () async {
    final p = await addLunchDinnerPerson();
    final tomorrow = DateTime.now().add(const Duration(days: 1));

    await store.setMealDelivered(p.id, tomorrow, MealType.lunch,
        delivered: true);
    expect(store.recordFor(p.id, tomorrow, MealType.lunch), isNull);
  });

  test('reminderPlan emits a per-person reminder naming the meal and items', () async {
    await addLunchDinnerPerson();
    await store.updateSettings(store.settings.copyWith(
      remindersEnabled: true,
      reminderLeadMin: 15,
      lunchCutoffMin: 15 * 60,
      dinnerCutoffMin: 22 * 60,
    ));
    final t = DateTime.now();
    final now = DateTime(t.year, t.month, t.day, 10, 0); // before both cutoffs

    final plan = store.reminderPlan(now);

    // No breakfast subscriber → no breakfast reminder.
    expect(plan.any((r) => r.meal == MealType.breakfast), false);

    final lunch = plan.where((r) => r.meal == MealType.lunch).toList();
    expect(lunch.length, 1); // one pending person
    expect(lunch.first.personName, 'Asha');
    expect(lunch.first.items, 'Dal rice');
    expect(lunch.first.price, 60);
    expect(lunch.first.fireAt,
        DateTime(t.year, t.month, t.day, 14, 45)); // 15 min before
  });

  test('reminderPlan schedules one reminder per pending person', () async {
    await addLunchDinnerPerson(); // Asha
    final bob = Person(
      id: store.newId(),
      name: 'Bob',
      meals: const [Meal(type: MealType.lunch, items: 'Thali', price: 70)],
    );
    await store.addPerson(bob);
    await store.updateSettings(store.settings.copyWith(
      remindersEnabled: true,
      reminderLeadMin: 15,
      lunchCutoffMin: 15 * 60,
    ));
    final t = DateTime.now();
    final now = DateTime(t.year, t.month, t.day, 10, 0);

    // Asha's lunch is set; Bob's is still pending.
    await store.setMealDelivered(
        store.people.first.id, now, MealType.lunch, delivered: true);

    final lunch =
        store.reminderPlan(now).where((r) => r.meal == MealType.lunch).toList();
    expect(lunch.length, 1);
    expect(lunch.single.personName, 'Bob');
  });

  test('a skipped (unchecked) meal counts as decided and suppresses the reminder', () async {
    await addLunchDinnerPerson(); // Asha
    final bob = Person(
      id: store.newId(),
      name: 'Bob',
      meals: const [Meal(type: MealType.lunch, items: 'Thali', price: 70)],
    );
    await store.addPerson(bob);
    await store.updateSettings(store.settings.copyWith(
      remindersEnabled: true,
      reminderLeadMin: 15,
      lunchCutoffMin: 15 * 60,
    ));
    final t = DateTime.now();
    final now = DateTime(t.year, t.month, t.day, 10, 0);

    // Asha's lunch is explicitly marked NOT delivered (unchecked); Bob untouched.
    await store.setMealDelivered(
        store.people.first.id, now, MealType.lunch, delivered: false);

    final lunch =
        store.reminderPlan(now).where((r) => r.meal == MealType.lunch).toList();
    // A decision exists for Asha (skipped) → only the untouched Bob is pending.
    expect(lunch.length, 1);
    expect(lunch.single.personName, 'Bob');
  });

  test('reminderPlan rolls a meal to tomorrow once everyone is set', () async {
    final p = await addLunchDinnerPerson();
    await store.updateSettings(store.settings.copyWith(
      remindersEnabled: true,
      reminderLeadMin: 15,
      lunchCutoffMin: 15 * 60,
    ));
    final t = DateTime.now();
    final now = DateTime(t.year, t.month, t.day, 10, 0);

    await store.setMealDelivered(p.id, now, MealType.lunch, delivered: true);

    final lunch =
        store.reminderPlan(now).where((r) => r.meal == MealType.lunch).toList();
    // The only subscriber is set today → reminder moves to tomorrow.
    expect(lunch.length, 1);
    expect(lunch.single.fireAt,
        DateTime(t.year, t.month, t.day, 14, 45).add(const Duration(days: 1)));
  });

  test('per-day notes round-trip', () async {
    final p = await addLunchDinnerPerson();
    final day = DateTime.now().subtract(const Duration(days: 1));

    await store.setNote(p.id, day, '  extra spicy  ');
    expect(store.noteFor(p.id, day), 'extra spicy'); // trimmed

    await store.setNote(p.id, day, '');
    expect(store.noteFor(p.id, day), ''); // cleared
  });
}
