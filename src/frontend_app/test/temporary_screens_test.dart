import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend_app/ledger.dart';
import 'package:frontend_app/models.dart';
import 'package:frontend_app/screens/budgets_screen.dart';
import 'package:frontend_app/screens/overview_screen.dart';
import 'package:frontend_app/theme.dart';

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

BudgetCategory temporary(
  String name, {
  required CategoryStatus status,
  required double target,
  DateTime? start,
  DateTime? end,
  List<Expense>? expenses,
}) {
  final first = start ?? today();
  return BudgetCategory(
    id: name,
    name: name,
    kind: CategoryKind.temporary,
    frequency: CategoryFrequency.monthly,
    anchorDate: first,
    endDate: end,
    periodStart: first,
    periodEnd: end,
    status: status,
    target: target,
    expenses: expenses,
  );
}

Ledger ledgerWith(List<BudgetCategory> categories) {
  final ledger = Ledger();
  ledger.budgets.add(Budget(id: 'b', name: 'Home', members: [], categories: categories));
  return ledger;
}

Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  final ended = temporary(
    'Summer trip',
    status: CategoryStatus.ended,
    target: 900,
    start: today().subtract(const Duration(days: 60)),
    end: today().subtract(const Duration(days: 30)),
  );
  final upcoming = temporary(
    'Christmas',
    status: CategoryStatus.upcoming,
    target: 600,
    start: today().add(const Duration(days: 30)),
    end: today().add(const Duration(days: 60)),
  );
  final running = temporary('Gaming PC', status: CategoryStatus.active, target: 2000);

  testWidgets('only running categories are in the list, the rest are behind Past and upcoming', (tester) async {
    final ledger = ledgerWith([running, ended, upcoming]);
    await show(tester, BudgetDetailScreen(ledger: ledger, budget: ledger.budgets.first));

    expect(find.text('Gaming PC'), findsOneWidget);
    expect(find.text('Summer trip'), findsNothing);
    expect(find.text('Christmas'), findsNothing);
    expect(find.byKey(const Key('past-and-upcoming')), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // two categories are not running

    await tester.tap(find.byKey(const Key('past-and-upcoming')));
    await tester.pumpAndSettle();

    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Ended'), findsOneWidget);
    expect(find.text('Christmas'), findsOneWidget);
    expect(find.text('Summer trip'), findsOneWidget);
    expect(find.text('Gaming PC'), findsNothing);
  });

  testWidgets('without inactive categories there is no Past and upcoming row', (tester) async {
    final ledger = ledgerWith([running]);
    await show(tester, BudgetDetailScreen(ledger: ledger, budget: ledger.budgets.first));

    expect(find.text('Gaming PC'), findsOneWidget);
    expect(find.byKey(const Key('past-and-upcoming')), findsNothing);
  });

  testWidgets('a running temporary category over its limit shows on the Overview, an ended one does not', (tester) async {
    final overRunning = temporary(
      'Gaming PC',
      status: CategoryStatus.active,
      target: 100,
      expenses: [Expense(id: 'a', label: 'GPU', amount: 150, date: today())],
    );
    final overEnded = temporary(
      'Summer trip',
      status: CategoryStatus.ended,
      target: 100,
      start: today().subtract(const Duration(days: 60)),
      end: today().subtract(const Duration(days: 30)),
      expenses: [Expense(id: 'b', label: 'Hotel', amount: 500, date: today().subtract(const Duration(days: 40)))],
    );
    final ledger = ledgerWith([overRunning, overEnded]);
    await show(tester, Scaffold(body: OverviewScreen(ledger: ledger))); // the app puts it inside a Scaffold

    expect(find.text('Over the limit'), findsOneWidget);
    expect(find.text('Over \$50.00'), findsOneWidget); // only the running one
    expect(find.text('GPU'), findsOneWidget); // its spending is listed
  });
}
