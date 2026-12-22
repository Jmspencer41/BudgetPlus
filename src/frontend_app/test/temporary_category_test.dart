import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend_app/dialogs.dart';
import 'package:frontend_app/models.dart';
import 'package:frontend_app/theme.dart';

DateTime d(String date) => DateTime.parse(date);

Expense spent(double amount, String date) => Expense(id: 'e$date$amount', label: 'x', amount: amount, date: d(date));

BudgetCategory temporary({
  String start = '2026-10-01',
  String? end = '2026-12-31',
  bool repeats = false,
  CategoryStatus status = CategoryStatus.active,
  double target = 100,
  List<Expense>? expenses,
  String? periodStart,
  String? periodEnd,
}) {
  return BudgetCategory(
    id: 't',
    name: 'Christmas',
    kind: CategoryKind.temporary,
    frequency: CategoryFrequency.monthly,
    anchorDate: d(start),
    endDate: end == null ? null : d(end),
    repeatsYearly: repeats,
    status: status,
    periodStart: d(periodStart ?? start),
    periodEnd: periodEnd != null ? d(periodEnd) : (end == null ? null : d(end)),
    target: target,
    expenses: expenses,
  );
}

void main() {
  group('dates', () {
    test('a leap day moves to Feb 28 in other years', () {
      expect(addYears(d('2028-02-29'), 1), d('2029-02-28'));
      expect(addYears(d('2028-02-29'), 4), d('2032-02-29'));
      expect(addYears(d('2026-10-01'), 1), d('2027-10-01'));
    });

    test('a one time window contains its first and last day, and nothing outside', () {
      final category = temporary();
      expect(category.windowContains(d('2026-10-01')), isTrue);
      expect(category.windowContains(d('2026-12-31')), isTrue);
      expect(category.windowContains(d('2026-09-30')), isFalse);
      expect(category.windowContains(d('2027-01-01')), isFalse);
    });

    test('a window with no end date contains everything from the start', () {
      final category = temporary(end: null);
      expect(category.windowContains(d('2026-09-30')), isFalse);
      expect(category.windowContains(d('2031-06-01')), isTrue);
    });

    test('a yearly window contains the same dates every year, but not before the first one', () {
      final category = temporary(repeats: true);
      expect(category.windowContains(d('2026-11-15')), isTrue);
      expect(category.windowContains(d('2028-12-31')), isTrue);
      expect(category.windowContains(d('2027-03-01')), isFalse);
      expect(category.windowContains(d('2025-11-15')), isFalse);
    });

    test('a yearly window that crosses new year works on both sides', () {
      final category = temporary(start: '2026-11-15', end: '2027-02-15', repeats: true);
      expect(category.windowContains(d('2026-12-20')), isTrue);
      expect(category.windowContains(d('2028-01-10')), isTrue);
      expect(category.windowContains(d('2027-06-01')), isFalse);
    });

    test('recurring categories and goals accept any date', () {
      final recurring = BudgetCategory(
        id: 'r',
        name: 'Groceries',
        kind: CategoryKind.recurring,
        frequency: CategoryFrequency.monthly,
        anchorDate: d('2026-01-01'),
        target: 100,
      );
      expect(recurring.windowContains(d('1999-01-01')), isTrue);
    });

    test('the suggested expense date is today while running, otherwise inside the dates', () {
      final today = d('2026-11-20');
      expect(temporary().suggestedExpenseDate(today), today);
      expect(temporary(status: CategoryStatus.upcoming, start: '2026-12-01').suggestedExpenseDate(today), d('2026-12-01'));
      expect(temporary(status: CategoryStatus.ended, start: '2026-08-01', end: '2026-08-31').suggestedExpenseDate(today), d('2026-08-31'));
    });
  });

  group('limits', () {
    test('spending counts only inside the window', () {
      final category = temporary(expenses: [spent(30, '2026-11-01'), spent(20, '2026-12-31'), spent(99, '2027-01-02')]);
      expect(category.current, 50);
      expect(category.remaining, 50);
    });

    test('a window with no end counts everything from its start', () {
      final category = temporary(end: null, expenses: [spent(30, '2026-11-01'), spent(20, '2031-01-01'), spent(99, '2026-01-01')]);
      expect(category.current, 50);
    });

    test('exactly the limit says reached, not over; one cent more is over', () {
      final reached = temporary(expenses: [spent(60, '2026-11-01'), spent(40, '2026-11-02')]);
      expect(reached.limitReached, isTrue);
      expect(reached.isOver, isFalse);

      final over = temporary(expenses: [spent(60, '2026-11-01'), spent(40.01, '2026-11-02')]);
      expect(over.isOver, isTrue);
      expect(over.limitReached, isFalse);

      expect(temporary(expenses: [spent(10, '2026-11-01')]).limitReached, isFalse);
    });

    test('recurring categories never say limit reached', () {
      final recurring = BudgetCategory(
        id: 'r',
        name: 'Groceries',
        kind: CategoryKind.recurring,
        frequency: CategoryFrequency.monthly,
        anchorDate: d('2026-11-01'),
        periodStart: d('2026-11-01'),
        periodEnd: d('2026-11-30'),
        target: 100,
        expenses: [spent(100, '2026-11-05')],
      );
      expect(recurring.limitReached, isFalse);
    });
  });

  group('budget totals', () {
    Budget budget() {
      return Budget(
        id: 'b',
        name: 'Home',
        members: [],
        categories: [
          BudgetCategory(
            id: 'r',
            name: 'Groceries',
            kind: CategoryKind.recurring,
            frequency: CategoryFrequency.monthly,
            anchorDate: d('2026-11-01'),
            periodStart: d('2026-11-01'),
            periodEnd: d('2026-11-30'),
            target: 400,
            expenses: [spent(100, '2026-11-05')],
          ),
          BudgetCategory(id: 'g', name: 'Car fund', kind: CategoryKind.goal, frequency: CategoryFrequency.monthly, target: 5000, expenses: [spent(500, '2026-11-06')]),
          temporary(target: 700, expenses: [spent(200, '2026-11-07')]),
          temporary(target: 900, status: CategoryStatus.ended, start: '2026-01-01', end: '2026-01-31', expenses: [spent(50, '2026-11-08')]),
        ],
      );
    }

    test('totals count recurring limits and running temporary ones, not goals or ended ones', () {
      expect(budget().totalLimit, 1100);
      expect(budget().totalSpent, 300);
    });

    test('spending this month counts every limit, running or not, but not goals', () {
      expect(budget().spentDuring(d('2026-11-15')), 350);
    });
  });

  group('saved copy', () {
    test('the temporary fields survive the device cache', () {
      final copy = BudgetCategory.fromJson(temporary(repeats: true, status: CategoryStatus.upcoming).toJson());
      expect(copy.kind, CategoryKind.temporary);
      expect(copy.repeatsYearly, isTrue);
      expect(copy.status, CategoryStatus.upcoming);
      expect(copy.endDate, d('2026-12-31'));
      expect(copy.anchorDate, d('2026-10-01'));
    });

    test('an older saved copy without the new fields still loads as an active category', () {
      final copy = BudgetCategory.fromJson({'id': 'x', 'name': 'Old', 'kind': 'recurring', 'frequency': 'monthly', 'target': 10});
      expect(copy.status, CategoryStatus.active);
      expect(copy.repeatsYearly, isFalse);
      expect(copy.endDate, isNull);
    });
  });

  group('category dialog', () {
    Future<void> openDialog(WidgetTester tester, {required bool allowTemporary, BudgetCategory? existing, required void Function(BudgetCategory?) onResult}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async => onResult(await showCategoryDialog(context, existing: existing, allowTemporary: allowTemporary)),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> chooseTemporary(WidgetTester tester) async {
      await tester.tap(find.byType(DropdownButtonFormField<CategoryKind>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Temporary').last);
      await tester.pumpAndSettle();
    }

    testWidgets('a temporary category always has an end date, and does not repeat unless asked', (tester) async {
      BudgetCategory? result;
      await openDialog(tester, allowTemporary: true, onResult: (value) => result = value);
      await tester.enterText(find.byKey(const Key('category-name-field')), 'Gaming PC');
      await tester.enterText(find.byKey(const Key('category-amount-field')), '2000');
      await chooseTemporary(tester);

      expect(find.text('Starts'), findsOneWidget);
      expect(find.text('Ends'), findsOneWidget);
      expect(find.byKey(const Key('category-has-end')), findsNothing); // no way to turn the end date off
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(result!.kind, CategoryKind.temporary);
      expect(result!.target, 2000);
      expect(result!.endDate, isNotNull);
      expect(result!.endDate!.isAfter(result!.anchorDate!), isTrue);
      expect(result!.repeatsYearly, isFalse);
    });

    testWidgets('a temporary category that repeats every year', (tester) async {
      BudgetCategory? result;
      await openDialog(tester, allowTemporary: true, onResult: (value) => result = value);
      await tester.enterText(find.byKey(const Key('category-name-field')), 'Christmas');
      await tester.enterText(find.byKey(const Key('category-amount-field')), '600');
      await chooseTemporary(tester);
      await tester.tap(find.byKey(const Key('category-repeats')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(result!.endDate, isNotNull);
      expect(result!.repeatsYearly, isTrue);
    });

    testWidgets('a repeating window a year or longer is refused', (tester) async {
      BudgetCategory? result;
      final existing = temporary(start: '2026-10-01', end: '2027-10-01');
      await openDialog(tester, allowTemporary: true, existing: existing, onResult: (value) => result = value);
      await tester.tap(find.byKey(const Key('category-repeats')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('A category that repeats every year must be shorter than a year.'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('the Temporary type is not offered when it is not allowed', (tester) async {
      await openDialog(tester, allowTemporary: false, onResult: (_) {});
      await tester.tap(find.byType(DropdownButtonFormField<CategoryKind>));
      await tester.pumpAndSettle();
      expect(find.text('Temporary'), findsNothing);
      expect(find.text('Savings goal'), findsWidgets);
    });

    testWidgets('editing a temporary category opens with its saved dates', (tester) async {
      BudgetCategory? result;
      final existing = temporary(start: '2026-10-01', end: '2026-12-31', repeats: true, target: 600);
      await openDialog(tester, allowTemporary: true, existing: existing, onResult: (value) => result = value);

      expect(find.text('Oct 1, 2026'), findsOneWidget);
      expect(find.text('Dec 31, 2026'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(result!.id, 't');
      expect(result!.anchorDate, d('2026-10-01'));
      expect(result!.endDate, d('2026-12-31'));
      expect(result!.repeatsYearly, isTrue);
    });
  });

  group('outside the dates warning', () {
    Future<bool?> ask(WidgetTester tester, BudgetCategory category, DateTime date, String button) async {
      bool? answer;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async => answer = await confirmExpenseDate(context, category, date),
                  child: const Text('log'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('log'));
      await tester.pumpAndSettle();
      if (button.isNotEmpty) {
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
      }
      return answer;
    }

    testWidgets('a date inside the dates goes straight through', (tester) async {
      final answer = await ask(tester, temporary(), d('2026-11-15'), '');
      expect(answer, isTrue);
      expect(find.text('Outside its dates'), findsNothing);
    });

    testWidgets('a date outside asks, and Add anyway says yes', (tester) async {
      final category = temporary();
      bool? answer;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => answer = await confirmExpenseDate(context, category, d('2027-02-01')),
                child: const Text('log'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('log'));
      await tester.pumpAndSettle();
      expect(find.text('Outside its dates'), findsOneWidget);
      expect(find.textContaining('Christmas'), findsWidgets);
      await tester.tap(find.text('Add anyway'));
      await tester.pumpAndSettle();
      expect(answer, isTrue);
    });

    testWidgets('Cancel says no', (tester) async {
      final answer = await ask(tester, temporary(), d('2027-02-01'), 'Cancel');
      expect(answer, isFalse);
    });
  });
}
